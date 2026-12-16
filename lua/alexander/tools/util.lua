-- Shared basics for the tool installer: folders, the log, messages, JSON files and running programs.
-- Every other file in lua/alexander/tools uses this one; it uses none of them (only lua/alexander/util).
local M = {}

M.is_win = vim.fn.has("win32") == 1
M.path_sep = M.is_win and ";" or ":"

-- NVIM_TOOLS_DIR: use another folder (for testing).
M.root = vim.env.NVIM_TOOLS_DIR or vim.fs.joinpath(vim.fn.stdpath("data"), "tools")
M.bin = vim.fs.joinpath(M.root, "bin")
M.packages = vim.fs.joinpath(M.root, "packages")
M.log_file = vim.fs.joinpath(M.root, "tools.log")
M.mason_root = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
M.mason_bin = vim.fs.joinpath(M.mason_root, "bin")

-- The search path as Neovim got it, before setup() put our folder and Mason's in front (set by setup()).
M.system_path = nil

---Folder of a tool's own copy: packages/<name>.
function M.pkg_dir(tool)
	return vim.fs.joinpath(M.packages, tool.name)
end

function M.notify(msg, level)
	vim.schedule(function()
		vim.notify(msg, level or vim.log.levels.INFO, { title = "Tools" })
	end)
end

function M.log(text)
	vim.fn.mkdir(M.root, "p")
	local f = io.open(M.log_file, "ab")
	if f then
		f:write(os.date("[%Y-%m-%d %H:%M:%S] ") --[[@as string]], text, "\n")
		f:close()
	end
end

-- JSON files: the config's shared helper.
local json = require("alexander.util.json")
M.read_json = json.read
M.write_json = json.write

---Replace the folder `dir` with the finished folder `new` (an install is built next to the old copy and swapped in only
---when complete, so a failed download or install never breaks the copy that works). On failure the old copy stays and
---`new` is removed: Windows doesn't let a folder be moved while a program in it runs (e.g. an open language server).
---@return boolean ok, string|nil err
function M.swap_in(new, dir)
	local old = dir .. ".old"
	vim.fn.delete(old, "rf")
	if vim.uv.fs_stat(dir) then
		local moved, err = vim.uv.fs_rename(dir, old)
		if not moved then
			vim.fn.delete(new, "rf")
			return false, "can't replace the current copy (is it running? close Neovim's use of it and retry): " .. err
		end
	end
	local placed, err = vim.uv.fs_rename(new, dir)
	if not placed then
		vim.uv.fs_rename(old, dir) -- put the old copy back
		vim.fn.delete(new, "rf")
		return false, "can't move the new copy into place: " .. err
	end
	vim.fn.delete(old, "rf") -- (a leftover is removed by the next install)
	return true
end

---------------------------------------------------------------------------------------------------- running programs

-- npm is a .cmd script on Windows, which can only be started through cmd.exe.
local function command(args)
	if M.is_win and args[1] == "npm" then
		return vim.list_extend({ "cmd.exe", "/c" }, args)
	end
	return args
end

---Run a program without blocking; `cb(result)` runs on the main loop (Neovim functions are allowed there).
---Output goes to the log. A program that can't be started gives `{ code = -1, stderr = <reason> }`.
function M.run(args, opts, cb)
	args = command(args)
	M.log("$ " .. table.concat(args, " "))
	-- The exit callback runs where Neovim functions aren't allowed; continue on the main loop.
	local ok, err = pcall(
		vim.system,
		args,
		vim.tbl_extend("force", { text = true }, opts or {}),
		vim.schedule_wrap(function(res)
			local out = vim.trim((res.stdout or "") .. "\n" .. (res.stderr or ""))
			if out ~= "" then
				M.log(out)
			end
			cb(res)
		end)
	)
	if not ok then
		M.log("failed to start: " .. tostring(err))
		cb({ code = -1, stdout = "", stderr = tostring(err) })
	end
end

---The last meaningful line of a program's output, for short error messages.
function M.first_line(res)
	local text = vim.trim(res.stderr ~= "" and res.stderr or (res.stdout or ""))
	return (text:match("[^\n]*[%w][^\n]*$") or text):sub(1, 200)
end

return M
