-- The small start scripts in tools/bin that point to each program inside packages/<name>. tools/bin is first on
-- Neovim's search path, so these are what Neovim finds. Windows: `<name>.cmd`; elsewhere: a `#!/bin/sh` script.
-- A recipe's `env = { [os] = { NAME = "value" } }` sets environment variables for that tool only (os: platform.lua).
local platform = require("alexander.tools.platform")
local util = require("alexander.tools.util")

local M = {}

-- `lines`: one per variable, written before the program starts.
local function write(bin, target, lines)
	vim.fn.mkdir(util.bin, "p")
	if util.is_win then
		local f = assert(io.open(vim.fs.joinpath(util.bin, bin .. ".cmd"), "wb"))
		f:write(lines .. '@call "' .. target:gsub("/", "\\") .. '" %*\r\n')
		f:close()
	else
		local path = vim.fs.joinpath(util.bin, bin)
		local f = assert(io.open(path, "wb"))
		f:write("#!/bin/sh\n" .. lines .. "exec '" .. target:gsub("'", "'\\''") .. '\' "$@"\n')
		f:close()
		vim.uv.fs_chmod(path, 493) -- 0755
	end
end

---Remove the tool's start scripts.
function M.remove(tool)
	for _, bin in ipairs(tool.bins) do
		os.remove(vim.fs.joinpath(util.bin, util.is_win and (bin .. ".cmd") or bin))
	end
end

---(Re)create the tool's start scripts from its receipt (`bins` = { [program] = path inside packages/<name> }).
function M.link(tool, receipt)
	M.remove(tool)
	local env = (tool.env or {})[platform.platform()] or {}
	local lines = {}
	for _, name in ipairs(vim.fn.sort(vim.tbl_keys(env))) do
		lines[#lines + 1] = (util.is_win and '@set "%s=%s"\r\n' or "export %s='%s'\n"):format(name, env[name])
	end
	for bin, rel in pairs(receipt.bins) do
		write(bin, vim.fs.joinpath(util.pkg_dir(tool), rel), table.concat(lines))
	end
end

return M
