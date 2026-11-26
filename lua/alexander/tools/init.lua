-- The config's own tool installer (language servers, formatters, linters). Mason stays: as a browser and as the
-- second source. Tools are installed into Neovim's data folder (`stdpath("data")/tools`), never globally, never with
-- sudo, never automatically. The tool list with the install recipes is `lua/alexander/tools/list.lua`.
--
-- Which copy Neovim uses (search path order): 1. ours (`tools/bin`)  2. Mason (`mason/bin`)  3. the system's.
-- Copies from Mason or the system are used as they are and never changed by this module.
--
-- Commands: :Tools (window), :ToolsInstall [name...] (no name: install the missing ones), :ToolsInstallAll (our copy
-- of every tool, even where Mason/system copies exist), :ToolsUpdate [name...], :ToolsUninstall name...,
-- :checkhealth alexander.tools.
local M = {}

M.list = require("alexander.tools.list")

local uv = vim.uv
local is_win = vim.fn.has("win32") == 1
local sep = is_win and ";" or ":"

-- NVIM_TOOLS_DIR: use another folder (for testing).
M.root = vim.env.NVIM_TOOLS_DIR or vim.fs.joinpath(vim.fn.stdpath("data"), "tools")
M.bin = vim.fs.joinpath(M.root, "bin")
M.mason_bin = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin")
local packages = vim.fs.joinpath(M.root, "packages")
M.log_file = vim.fs.joinpath(M.root, "tools.log")
local MAX_JOBS = 4

local system_path -- PATH as Neovim got it (without our folder and Mason's)
local by_name = {}
for _, tool in ipairs(M.list) do
	by_name[tool.name] = tool
end

local function notify(msg, level)
	vim.schedule(function()
		vim.notify(msg, level or vim.log.levels.INFO, { title = "Tools" })
	end)
end

local function log(text)
	vim.fn.mkdir(M.root, "p")
	local f = io.open(M.log_file, "a")
	if f then
		f:write(os.date("[%Y-%m-%d %H:%M:%S] "), text, "\n")
		f:close()
	end
end

---------------------------------------------------------------------------------------------------- platform

---@return string os "darwin" | "linux" | "win", string arch "arm64" | "x64", string|nil libc "gnu" | "musl"
function M.platform()
	local u = uv.os_uname()
	local os_name = u.sysname == "Darwin" and "darwin" or (u.sysname:match("^Windows") and "win") or "linux"
	local m = (u.machine or ""):lower()
	local arch = (m == "arm64" or m == "aarch64") and "arm64" or ((m == "x86_64" or m == "amd64" or m == "x64") and "x64")
		or m
	local libc = os_name == "linux" and (vim.fn.glob("/lib/ld-musl-*") ~= "" and "musl" or "gnu") or nil
	return os_name, arch, libc
end

---Apple Silicon Macs can run Intel programs when Rosetta 2 is installed.
function M.rosetta()
	return uv.fs_stat("/Library/Apple/usr/libexec/oah/libRosettaRuntime") ~= nil
end

-- Asset keys to try, most specific first (e.g. linux_x64_gnu, then linux_x64). On ARM, an Intel build is the last
-- resort where it can run: Windows on ARM emulates x64, Apple Silicon with Rosetta 2.
local function platform_keys()
	local os_name, arch, libc = M.platform()
	local base = os_name .. "_" .. arch
	local keys = libc and { base .. "_" .. libc, base } or { base }
	if arch == "arm64" and (os_name == "win" or (os_name == "darwin" and M.rosetta())) then
		keys[#keys + 1] = os_name .. "_x64"
	end
	return keys
end

---------------------------------------------------------------------------------------------------- finding copies

local function exe_names(name)
	return is_win and { name .. ".exe", name .. ".cmd", name .. ".bat", name } or { name }
end

---First executable `name` in a search-path string (or a single folder).
function M.find_in(path_string, name)
	for dir in vim.gsplit(path_string or "", sep, { plain = true }) do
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

local function pkg_dir(tool)
	return vim.fs.joinpath(packages, tool.name)
end

local function read_json(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local ok, data = pcall(vim.json.decode, f:read("*a"))
	f:close()
	return ok and data or nil
end

local function write_json(path, data)
	local f = assert(io.open(path, "w"))
	f:write(vim.json.encode(data))
	f:close()
end

function M.receipt(tool)
	return read_json(vim.fs.joinpath(pkg_dir(tool), "receipt.json"))
end

local function mason_version(tool)
	if not tool.mason then
		return nil
	end
	local r = read_json(vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "packages", tool.mason, "mason-receipt.json"))
	local id = r and r.source and r.source.id
	return id and id:match("@([^@]+)$") or nil
end

-- Whether a program runs (`--version` exits 0); remembered for the session.
local works_cache = {}
local function works(path)
	if works_cache[path] == nil then
		local ok, res = pcall(function()
			return vim.system({ path, "--version" }, { text = true, timeout = 5000 }):wait()
		end)
		works_cache[path] = ok and res.code == 0
	end
	return works_cache[path]
end

---Where a tool is available: our copy, Mason's, the system's, and which one Neovim uses.
function M.status(tool)
	local name = tool.bins[1]
	local receipt = M.receipt(tool)
	local own = receipt and M.find_in(M.bin, name) and receipt or nil
	local mason = M.find_in(M.mason_bin, name)
	local system = M.find_in(system_path or vim.env.PATH, name)
	local broken
	if system and tool.verify and not works(system) then
		broken, system = system, nil -- e.g. rustup's stand-in without the component
	end
	return {
		own = own,
		mason = mason and { path = mason, version = mason_version(tool) } or nil,
		system = system,
		broken = broken,
		active = own and "ours" or mason and "Mason" or system and "system" or nil,
	}
end

---------------------------------------------------------------------------------------------------- prerequisites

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
	curl = { darwin = "comes with macOS", linux = "sudo apt install curl  (or dnf/pacman)", win = "comes with Windows 10+" },
	tar = { darwin = "comes with macOS", linux = "sudo apt install tar  (or dnf/pacman)", win = "comes with Windows 10+" },
	unzip = { linux = "sudo apt install unzip  (or dnf/pacman)" },
	gzip = { darwin = "comes with macOS", linux = "sudo apt install gzip  (or dnf/pacman)" },
}

---Programs a source needs, e.g. { "npm" } or { "curl", "tar" }.
local function needs(tool)
	if tool.npm then
		return { "npm" }
	elseif tool.pypi then
		return { "uv" }
	end
	local list = { "curl" }
	local os_name = M.platform()
	local file = ""
	for _, key in ipairs(platform_keys()) do
		if tool.github.assets[key] then
			file = tool.github.assets[key].file
			break
		end
	end
	if file:match("%.zip$") then
		table.insert(list, os_name == "linux" and "unzip" or "tar")
	elseif file:match("%.tar%.gz$") then
		table.insert(list, "tar")
	elseif file:match("%.gz$") then
		table.insert(list, "gzip")
	end
	return list
end

function M.hint(program)
	local os_name = M.platform()
	local h = install_hints[program]
	return h and h[os_name] or ("install " .. program)
end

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

local function missing_prereqs(tool)
	local missing = {}
	for _, program in ipairs(needs(tool)) do
		if vim.fn.executable(program) == 0 then
			missing[#missing + 1] = program
		end
	end
	return missing
end

---------------------------------------------------------------------------------------------------- running commands

-- npm is a .cmd script on Windows, which can only be started through cmd.exe.
local function command(args)
	if is_win and args[1] == "npm" then
		return vim.list_extend({ "cmd.exe", "/c" }, args)
	end
	return args
end

local function run(args, opts, cb)
	args = command(args)
	log("$ " .. table.concat(args, " "))
	-- The exit callback runs where Neovim functions aren't allowed; continue on the main loop.
	local ok, err = pcall(vim.system, args, vim.tbl_extend("force", { text = true }, opts or {}), vim.schedule_wrap(function(res)
		local out = vim.trim((res.stdout or "") .. "\n" .. (res.stderr or ""))
		if out ~= "" then
			log(out)
		end
		cb(res)
	end))
	if not ok then
		log("failed to start: " .. tostring(err))
		cb({ code = -1, stdout = "", stderr = tostring(err) })
	end
end

local function first_line(res)
	local text = vim.trim(res.stderr ~= "" and res.stderr or (res.stdout or ""))
	return (text:match("[^\n]*[%w][^\n]*$") or text):sub(1, 200)
end

---------------------------------------------------------------------------------------------------- links in tools/bin

local function write_launcher(bin, target)
	vim.fn.mkdir(M.bin, "p")
	if is_win then
		local f = assert(io.open(vim.fs.joinpath(M.bin, bin .. ".cmd"), "wb"))
		f:write('@call "' .. target:gsub("/", "\\") .. '" %*\r\n')
		f:close()
	else
		local path = vim.fs.joinpath(M.bin, bin)
		local f = assert(io.open(path, "w"))
		f:write("#!/bin/sh\nexec '" .. target:gsub("'", "'\\''") .. "' \"$@\"\n")
		f:close()
		uv.fs_chmod(path, 493) -- 0755
	end
end

local function remove_launchers(tool)
	for _, bin in ipairs(tool.bins) do
		os.remove(vim.fs.joinpath(M.bin, is_win and (bin .. ".cmd") or bin))
	end
end

local function link(tool, receipt)
	remove_launchers(tool)
	for bin, rel in pairs(receipt.bins) do
		write_launcher(bin, vim.fs.joinpath(pkg_dir(tool), rel))
	end
end

---------------------------------------------------------------------------------------------------- sources

local sources = {}

-- npm: `npm install --prefix packages/<name>`; version from the first package's package.json.
sources.npm = {
	install = function(tool, cb)
		local dir = pkg_dir(tool)
		vim.fn.mkdir(dir, "p")
		local args = { "npm", "install", "--prefix", dir, "--no-fund", "--no-audit", "--loglevel=error" }
		for _, pkg in ipairs(tool.npm) do
			args[#args + 1] = pkg .. "@latest"
		end
		run(args, {}, function(res)
			if res.code ~= 0 then
				return cb("npm install failed: " .. first_line(res))
			end
			local meta = read_json(vim.fs.joinpath(dir, "node_modules", tool.npm[1], "package.json")) or {}
			local bins = {}
			for _, bin in ipairs(tool.bins) do
				bins[bin] = "node_modules/.bin/" .. bin .. (is_win and ".cmd" or "")
			end
			cb(nil, { source = "npm", version = meta.version or "?", bins = bins })
		end)
	end,
	latest = function(tool, cb)
		run({ "npm", "view", tool.npm[1], "version" }, {}, function(res)
			cb(res.code == 0 and vim.trim(res.stdout) or nil, res.code ~= 0 and first_line(res) or nil)
		end)
	end,
}

-- PyPI: `uv tool install` with uv's tool folder and bin folder inside our tools folder.
local function uv_env(tool)
	return { UV_TOOL_DIR = vim.fs.joinpath(M.root, "uv"), UV_TOOL_BIN_DIR = vim.fs.joinpath(pkg_dir(tool), "bin") }
end

local function uv_version(tool, cb)
	run({ "uv", "tool", "list" }, { env = uv_env(tool) }, function(res)
		local version = (res.stdout or ""):match("\n?" .. vim.pesc(tool.pypi) .. " v([%w%.%-%+]+)")
		cb(version)
	end)
end

sources.pypi = {
	install = function(tool, cb)
		vim.fn.mkdir(pkg_dir(tool), "p")
		run({ "uv", "tool", "install", "--force", "--upgrade", tool.pypi }, { env = uv_env(tool) }, function(res)
			if res.code ~= 0 then
				return cb("uv tool install failed: " .. first_line(res))
			end
			uv_version(tool, function(version)
				local bins = {}
				for _, bin in ipairs(tool.bins) do
					bins[bin] = "bin/" .. bin .. (is_win and ".exe" or "")
				end
				cb(nil, { source = "pypi", version = version or "?", bins = bins })
			end)
		end)
	end,
	latest = function(tool, cb)
		run({ "curl", "-fsSL", "https://pypi.org/pypi/" .. tool.pypi .. "/json" }, {}, function(res)
			local ok, data = pcall(vim.json.decode, res.stdout or "")
			cb(ok and data.info and data.info.version or nil, res.code ~= 0 and first_line(res) or nil)
		end)
	end,
	uninstall = function(tool, cb)
		run({ "uv", "tool", "uninstall", tool.pypi }, { env = uv_env(tool) }, function()
			cb()
		end)
	end,
}

-- GitHub: newest release, the file for this system, unpacked into packages/<name>.
local function asset_for(tool)
	for _, key in ipairs(platform_keys()) do
		if tool.github.assets[key] then
			return tool.github.assets[key]
		end
	end
end

-- Newest release tag from the redirect of github.com/<repo>/releases/latest (to .../releases/tag/<tag>). Not the
-- GitHub API: that allows only 60 requests an hour per address without login (shared on VPNs and CI machines).
local function github_latest(tool, cb)
	local url = "https://github.com/" .. tool.github.repo .. "/releases/latest"
	run({ "curl", "-sSIL", "-o", is_win and "NUL" or "/dev/null", "-w", "%{url_effective}", url }, {}, function(res)
		local tag = res.code == 0 and (res.stdout or ""):match("/releases/tag/([^/%s]+)%s*$")
		if not tag then
			return cb(nil, "GitHub: no release found for " .. tool.github.repo .. " (" .. first_line(res) .. ")")
		end
		cb(tag)
	end)
end

local function expand(text, tag)
	local plain = tag:gsub("^v", "")
	return (text:gsub("{version}", function()
		return tag
	end):gsub("{v}", function()
		return plain
	end))
end

-- On Windows use the built-in tar.exe (bsdtar, also unpacks .zip). A GNU tar earlier on the search path (Git for
-- Windows' Unix tools) reads "C:" in a path as a network host and fails.
local function tar_program()
	if is_win then
		local builtin = (vim.env.SystemRoot or "C:\\Windows") .. "\\System32\\tar.exe"
		if vim.fn.executable(builtin) == 1 then
			return builtin
		end
	end
	return "tar"
end

local function unpack_file(file, dir, cb)
	local os_name = M.platform()
	local function done(res, what)
		if res.code ~= 0 then
			return cb(what .. " failed: " .. first_line(res))
		end
		os.remove(file)
		cb()
	end
	if file:match("%.tar%.gz$") or file:match("%.tgz$") then
		run({ tar_program(), "-xzf", file, "-C", dir }, {}, function(res)
			done(res, "tar")
		end)
	elseif file:match("%.zip$") then
		if os_name == "linux" then
			run({ "unzip", "-oq", file, "-d", dir }, {}, function(res)
				done(res, "unzip")
			end)
		else -- bsdtar (macOS, Windows 10+) unpacks zip files
			run({ tar_program(), "-xf", file, "-C", dir }, {}, function(res)
				done(res, "tar")
			end)
		end
	elseif file:match("%.gz$") then
		run({ "gzip", "-df", file }, {}, function(res)
			if res.code ~= 0 then
				return cb("gzip failed: " .. first_line(res))
			end
			cb(nil, (file:gsub("%.gz$", ""))) -- unpacked file keeps the name without .gz
		end)
	else
		cb(nil, file) -- a plain program file (renamed to the recipe's `bin` if that differs)
	end
end

sources.github = {
	install = function(tool, cb)
		local asset = asset_for(tool)
		if not asset then
			return cb("no download for this system (" .. table.concat(platform_keys(), " / ") .. ")")
		end
		github_latest(tool, function(tag, err)
			if not tag then
				return cb(err)
			end
			local file = expand(asset.file, tag)
			local rel = expand(asset.bin, tag)
			local url = ("https://github.com/%s/releases/download/%s/%s"):format(tool.github.repo, tag, file)
			local dir = pkg_dir(tool)
			local tmp = dir .. ".new"
			vim.fn.delete(tmp, "rf")
			vim.fn.mkdir(tmp, "p")
			local download = vim.fs.joinpath(tmp, file)
			run({ "curl", "-fL", "--retry", "2", "-o", download, url }, {}, function(res)
				if res.code ~= 0 then
					return cb("download failed: " .. first_line(res))
				end
				unpack_file(download, tmp, function(unpack_err, unpacked)
					if unpack_err then
						return cb(unpack_err)
					end
					local target = vim.fs.joinpath(tmp, rel)
					if unpacked and unpacked ~= target then
						uv.fs_rename(unpacked, target)
					end
					if not uv.fs_stat(target) then
						return cb("program not found in the download: " .. rel)
					end
					if not is_win then
						uv.fs_chmod(target, 493)
					end
					-- Swap in the new version only when it's complete.
					local receipt_path = vim.fs.joinpath(dir, "receipt.json")
					vim.fn.delete(dir, "rf")
					uv.fs_rename(tmp, dir)
					local receipt = { source = "github", version = tag, bins = { [tool.bins[1]] = rel } }
					write_json(receipt_path, receipt)
					cb(nil, receipt, true)
				end)
			end)
		end)
	end,
	latest = function(tool, cb)
		github_latest(tool, cb)
	end,
}

---False when a GitHub tool publishes no build for this system (e.g. circom-lsp on Linux ARM).
function M.available(tool)
	return not tool.github or asset_for(tool) ~= nil
end

local function source_of(tool)
	return tool.npm and "npm" or tool.pypi and "pypi" or "github"
end

---------------------------------------------------------------------------------------------------- operations

-- Run `task(tool, done)` for each tool, at most MAX_JOBS at a time, then `finish(results)`.
local function each(tools, task, finish)
	local queue, results, running = vim.deepcopy(tools), {}, 0
	local function next_job()
		while running < MAX_JOBS and #queue > 0 do
			local tool = table.remove(queue, 1)
			running = running + 1
			task(tool, function(result)
				results[#results + 1] = { tool = tool, result = result }
				running = running - 1
				vim.schedule(next_job)
			end)
		end
		if running == 0 and #queue == 0 and finish then
			local f = finish
			finish = nil
			vim.schedule(function()
				f(results)
			end)
		end
	end
	next_job()
end

local function after_change()
	vim.schedule(function()
		-- New language servers start without a restart (servers found on the search path are enabled).
		local ok, lsp_bridge = pcall(require, "alexander.plugins.diagnostics.lsp.mason-lspconfig")
		if ok and lsp_bridge.enable_found then
			lsp_bridge.enable_found()
		end
		if M.refresh_window then
			M.refresh_window()
		end
	end)
end

local function install_one(tool, done)
	local missing = missing_prereqs(tool)
	if #missing > 0 then
		local hints = vim.tbl_map(function(p)
			return p .. " (" .. M.hint(p) .. ")"
		end, missing)
		return done("needs " .. table.concat(hints, ", "))
	end
	log("install " .. tool.name .. " from " .. source_of(tool))
	sources[source_of(tool)].install(tool, function(err, receipt, already_written)
		if err then
			log(tool.name .. ": " .. err)
			return done(err)
		end
		if not already_written then
			write_json(vim.fs.joinpath(pkg_dir(tool), "receipt.json"), receipt)
		end
		link(tool, receipt)
		done(nil, receipt.version)
	end)
end

local function report(verb, results)
	local ok, failed = {}, {}
	for _, r in ipairs(results) do
		if r.result == nil or type(r.result) == "table" then
			ok[#ok + 1] = r.tool.name
		else
			failed[#failed + 1] = r.tool.name .. ": " .. r.result
		end
	end
	if #failed > 0 then
		notify(("%s: %d done, %d failed\n%s\n(details: :ToolsLog)"):format(verb, #ok, #failed, table.concat(failed, "\n")), vim.log.levels.WARN)
	else
		notify(("%s: %d done (%s)"):format(verb, #ok, table.concat(ok, ", ")))
	end
	after_change()
end

local function resolve(names)
	local tools, unknown = {}, {}
	for _, name in ipairs(names) do
		if by_name[name] then
			tools[#tools + 1] = by_name[name]
		else
			unknown[#unknown + 1] = name
		end
	end
	if #unknown > 0 then
		notify("Unknown tool(s): " .. table.concat(unknown, ", ") .. " (see :Tools)", vim.log.levels.WARN)
	end
	return tools
end

---Install our copy. No names: every tool that is missing everywhere. `all`: our copy of every tool not ours yet.
function M.install(names, all)
	local tools = {}
	if names and #names > 0 then
		tools = resolve(names)
	else
		for _, tool in ipairs(M.list) do
			local st = M.status(tool)
			if M.available(tool) and ((all and not st.own) or (not all and not st.active)) then
				tools[#tools + 1] = tool
			end
		end
	end
	if #tools == 0 then
		return notify(all and "All tools already use our copy." or "Nothing missing. (:ToolsInstallAll installs our copy of tools found in Mason/system.)")
	end
	notify("Installing: " .. table.concat(vim.tbl_map(function(t)
		return t.name
	end, tools), ", "))
	each(tools, function(tool, done)
		install_one(tool, function(err)
			done(err)
		end)
	end, function(results)
		report("Install", results)
	end)
end

---Update our copies to the newest version (other copies are only reported).
function M.update(names)
	local tools = (names and #names > 0) and resolve(names) or M.list
	local ours, others = {}, {}
	for _, tool in ipairs(tools) do
		local st = M.status(tool)
		if st.own then
			ours[#ours + 1] = tool
		elseif st.active then
			others[#others + 1] = tool.name .. " (" .. st.active .. ")"
		end
	end
	if #others > 0 then
		notify("Not updated here (managed by Mason or the system; :ToolsInstall <name> installs our copy):\n"
			.. table.concat(others, ", "))
	end
	if #ours == 0 then
		return
	end
	local updated = {}
	each(ours, function(tool, done)
		local current = M.receipt(tool).version
		sources[source_of(tool)].latest(tool, function(latest, err)
			if not latest then
				return done("couldn't check the newest version: " .. tostring(err))
			end
			if latest == current then
				return done()
			end
			install_one(tool, function(install_err, version)
				if not install_err then
					updated[#updated + 1] = ("%s %s → %s"):format(tool.name, current, version)
				end
				done(install_err)
			end)
		end)
	end, function(results)
		if #updated > 0 then
			notify("Updated:\n" .. table.concat(updated, "\n"))
		end
		local failed = vim.tbl_filter(function(r)
			return type(r.result) == "string"
		end, results)
		if #failed > 0 then
			report("Update", results)
		elseif #updated == 0 then
			notify("All our tools are up to date.")
		end
		after_change()
	end)
end

---Remove our copies (Mason/system copies are not touched).
function M.uninstall(names)
	for _, tool in ipairs(resolve(names or {})) do
		local function remove()
			remove_launchers(tool)
			vim.fn.delete(pkg_dir(tool), "rf")
			notify("Removed our copy of " .. tool.name)
			after_change()
		end
		if not M.receipt(tool) then
			notify(tool.name .. ": no copy of ours installed")
		elseif tool.pypi and sources.pypi.uninstall then
			sources.pypi.uninstall(tool, vim.schedule_wrap(remove))
		else
			remove()
		end
	end
end

---------------------------------------------------------------------------------------------------- :Tools window

local function line_for(tool)
	local st = M.status(tool)
	local parts = {}
	if st.own then
		parts[#parts + 1] = ("ours %s (%s)"):format(st.own.version, st.own.source)
	end
	if st.mason then
		parts[#parts + 1] = "Mason" .. (st.mason.version and (" " .. st.mason.version) or "") .. (st.own and " (unused)" or "")
	end
	if st.system then
		parts[#parts + 1] = "system " .. vim.fn.fnamemodify(st.system, ":~") .. ((st.own or st.mason) and " (unused)" or "")
	end
	local icon = st.active and "✓" or (M.available(tool) and "✗" or "–")
	local missing = M.available(tool) and "missing" or "not available on this system (no build published)"
	return ("%s %-28s %s"):format(icon, tool.name, #parts > 0 and table.concat(parts, "  ·  ") or missing)
end

function M.open()
	local header = {
		" Neovim uses: ours → Mason → system.   ✓ found  ✗ missing",
		" i install ours   u update   x remove ours   I install missing   A install all ours   U update all",
		" l log   r refresh   q close",
		"",
	}
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	local width = math.min(120, vim.o.columns - 4)
	local height = math.min(#M.list + #header + 1, vim.o.lines - 4)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = height,
		row = math.floor((vim.o.lines - height) / 2) - 1,
		col = math.floor((vim.o.columns - width) / 2),
		style = "minimal",
		border = "rounded",
		title = " Tools ",
		title_pos = "center",
	})
	local function render()
		if not vim.api.nvim_buf_is_valid(buf) then
			M.refresh_window = nil
			return
		end
		local lines = vim.deepcopy(header)
		for _, tool in ipairs(M.list) do
			lines[#lines + 1] = " " .. line_for(tool)
		end
		vim.bo[buf].modifiable = true
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
		vim.bo[buf].modifiable = false
	end
	M.refresh_window = render
	render()
	vim.api.nvim_win_set_cursor(win, { #header + 1, 0 })
	local function tool_at_cursor()
		local index = vim.api.nvim_win_get_cursor(win)[1] - #header
		return M.list[index]
	end
	local function map(key, fn)
		vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, silent = true })
	end
	local function on_tool(fn)
		return function()
			local tool = tool_at_cursor()
			if tool then
				fn({ tool.name })
			end
		end
	end
	map("i", on_tool(M.install))
	map("u", on_tool(M.update))
	map("x", on_tool(M.uninstall))
	map("I", function()
		M.install()
	end)
	map("A", function()
		M.install(nil, true)
	end)
	map("U", function()
		M.update()
	end)
	map("r", render)
	map("l", function()
		vim.cmd("close")
		vim.cmd("split " .. vim.fn.fnameescape(M.log_file))
	end)
	map("q", "<cmd>close<CR>")
	map("<Esc>", "<cmd>close<CR>")
end

---------------------------------------------------------------------------------------------------- setup

---Put our folder (then Mason's) at the front of Neovim's search path and create the commands. Cheap: no checks.
function M.setup()
	if system_path then
		return
	end
	system_path = vim.env.PATH or ""
	vim.env.PATH = table.concat({ M.bin, M.mason_bin, system_path }, sep)

	local function complete(arg)
		return vim.tbl_filter(function(name)
			return name:find(arg, 1, true) == 1
		end, vim.tbl_keys(by_name))
	end
	local cmd = vim.api.nvim_create_user_command
	cmd("Tools", M.open, { desc = "Tools: show what is installed (ours / Mason / system)" })
	cmd("ToolsInstall", function(o)
		M.install(o.fargs)
	end, { nargs = "*", complete = complete, desc = "Tools: install missing tools, or our copy of the named ones" })
	cmd("ToolsInstallAll", function()
		M.install(nil, true)
	end, { desc = "Tools: install our copy of every tool" })
	cmd("ToolsUpdate", function(o)
		M.update(o.fargs)
	end, { nargs = "*", complete = complete, desc = "Tools: update our copies" })
	cmd("ToolsUninstall", function(o)
		M.uninstall(o.fargs)
	end, { nargs = "+", complete = complete, desc = "Tools: remove our copy" })
	cmd("ToolsLog", function()
		vim.cmd("split " .. vim.fn.fnameescape(M.log_file))
	end, { desc = "Tools: open the install log" })
end

return M
