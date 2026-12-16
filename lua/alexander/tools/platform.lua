-- The system the installer runs on: which OS and processor, where programs are found, and which helper programs
-- (curl, npm, uv, …) are there, with the command to install a missing one.
local util = require("alexander.tools.util")

local M = {}

---@return string os # darwin, linux or win
---@return string arch # arm64 or x64
---@return string|nil libc # gnu or musl (Linux only)
function M.platform()
	local u = vim.uv.os_uname()
	local os_name = u.sysname == "Darwin" and "darwin" or (u.sysname:match("^Windows") and "win") or "linux"
	local m = (u.machine or ""):lower()
	local arch = (m == "arm64" or m == "aarch64") and "arm64"
		or ((m == "x86_64" or m == "amd64" or m == "x64") and "x64")
		or m
	local libc = os_name == "linux" and (vim.fn.glob("/lib/ld-musl-*") ~= "" and "musl" or "gnu") or nil
	return os_name, arch, libc
end

---Apple Silicon Macs can run Intel programs when Rosetta 2 is installed.
function M.rosetta()
	return vim.uv.fs_stat("/Library/Apple/usr/libexec/oah/libRosettaRuntime") ~= nil
end

---Download keys to try, most specific first (e.g. linux_x64_gnu, then linux_x64). On ARM, an Intel build is the last
---resort where it can run: Windows on ARM emulates x64, Apple Silicon with Rosetta 2.
---@return string[]
function M.keys()
	local os_name, arch, libc = M.platform()
	local base = os_name .. "_" .. arch
	local keys = libc and { base .. "_" .. libc, base } or { base }
	if arch == "arm64" and (os_name == "win" or (os_name == "darwin" and M.rosetta())) then
		keys[#keys + 1] = os_name .. "_x64"
	end
	return keys
end

---------------------------------------------------------------------------------------------------- finding programs

local function exe_names(name)
	return util.is_win and { name .. ".exe", name .. ".cmd", name .. ".bat", name } or { name }
end

---First executable `name` in a search-path string (or a single folder).
---@return string|nil
function M.find_in(path_string, name)
	for dir in vim.gsplit(path_string or "", util.path_sep, { plain = true }) do
		if dir ~= "" then
			for _, file in ipairs(exe_names(name)) do
				local full = vim.fs.joinpath(dir, file)
				if vim.fn.executable(full) == 1 and vim.fn.isdirectory(full) == 0 then
					return full
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------- helper programs

local install_hints = {
	npm = {
		darwin = "brew install node  (or nvm, or https://nodejs.org)",
		linux = "install Node.js with your package manager or nvm (https://nodejs.org)",
		win = "winget install OpenJS.NodeJS.LTS  (or https://nodejs.org)",
	},
	uv = {
		darwin = "curl -LsSf https://astral.sh/uv/install.sh | sh",
		linux = "curl -LsSf https://astral.sh/uv/install.sh | sh",
		win = 'powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"',
	},
	curl = {
		darwin = "comes with macOS",
		linux = "sudo apt install curl  (or dnf/pacman)",
		win = "comes with Windows 10+",
	},
	tar = { darwin = "comes with macOS", linux = "sudo apt install tar  (or dnf/pacman)", win = "comes with Windows 10+" },
	unzip = { linux = "sudo apt install unzip  (or dnf/pacman)" },
	gzip = { darwin = "comes with macOS", linux = "sudo apt install gzip  (or dnf/pacman)" },
}

---How to install a helper program on this system.
function M.hint(program)
	local h = install_hints[program]
	return h and h[(M.platform())] or ("install " .. program)
end

---Helper programs the installer can use on this system (shown by :checkhealth).
function M.prerequisites()
	local list = { "curl", "tar", "npm", "uv" }
	local os_name = M.platform()
	if os_name == "linux" then
		vim.list_extend(list, { "unzip", "gzip" })
	elseif os_name == "darwin" then
		table.insert(list, "gzip")
	end
	return list
end

---The programs of `programs` that aren't installed.
---@param programs string[]
---@return string[]
function M.missing(programs)
	return vim.tbl_filter(function(program)
		return vim.fn.executable(program) == 0
	end, programs)
end

return M
