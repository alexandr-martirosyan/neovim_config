-- The config's own tool installer (language servers, formatters, linters). Mason stays: as a browser and as the
-- second source. Tools are installed into Neovim's data folder (`stdpath("data")/tools`), never globally, never with
-- sudo, never automatically.
--
-- Which copy Neovim uses (search path order): 1. ours (`tools/bin`)  2. Mason (`mason/bin`)  3. the system's.
-- Copies from Mason or the system are used as they are and never changed by this module.
--
-- Commands: :Tools (window), :ToolsInstall [name...] (no name: our copy of every tool, even where Mason/system copies
-- exist), :ToolsInstallMissing (only tools found nowhere), :ToolsUpdate [name...], :ToolsUninstall name..., :ToolsLog,
-- :checkhealth alexander.tools.
--
-- Files (each one job; this file only starts things and is the public interface):
--   list.lua        the tools and where each comes from (recipes)
--   sources/        one file per source (npm, pypi, github) with the same interface — see sources/init.lua
--   operations.lua  install / update / uninstall
--   status.lua      where copies are (ours / Mason / system) and which one is used
--   platform.lua    system detection, finding programs, helper programs (curl, npm, uv, …)
--   launchers.lua   start scripts in tools/bin
--   window.lua      the :Tools window
--   health.lua      :checkhealth alexander.tools
--   util.lua        folders, log, messages, JSON, running programs
-- Startup loads only this file and util.lua; the rest loads on first use.
local util = require("alexander.tools.util")

local M = {}

M.list = require("alexander.tools.list")
M.root = util.root
M.bin = util.bin
M.mason_bin = util.mason_bin
M.log_file = util.log_file

-- Public functions, forwarded to the file that implements them (loaded on first call).
local function forward(module, fn)
	return function(...)
		return require("alexander.tools." .. module)[fn](...)
	end
end

M.platform = forward("platform", "platform")
M.rosetta = forward("platform", "rosetta")
M.find_in = forward("platform", "find_in")
M.hint = forward("platform", "hint")
M.prerequisites = forward("platform", "prerequisites")
M.receipt = forward("status", "receipt")
M.status = forward("status", "status")
M.available = forward("status", "available")
M.copies = forward("status", "copies")
M.install = forward("operations", "install")
M.update = forward("operations", "update")
M.uninstall = forward("operations", "uninstall")
M.open = forward("window", "open")

---Put our folder (then Mason's) at the front of Neovim's search path and create the commands. Cheap: no checks.
function M.setup()
	if util.system_path then
		return
	end
	util.system_path = vim.env.PATH or ""
	vim.env.PATH = table.concat({ util.bin, util.mason_bin, util.system_path }, util.path_sep)

	local function complete(arg)
		local names = {}
		for _, tool in ipairs(M.list) do
			if tool.name:find(arg, 1, true) == 1 then
				names[#names + 1] = tool.name
			end
		end
		return names
	end
	local cmd = vim.api.nvim_create_user_command
	cmd("Tools", function()
		M.open()
	end, { desc = "Tools: show what is installed (ours / Mason / system)" })
	cmd("ToolsInstall", function(o)
		M.install(o.fargs)
	end, { nargs = "*", complete = complete, desc = "Tools: install our copy of every tool (or of the named ones)" })
	-- Replaced (2026-12-14): :ToolsInstall now does this; :ToolsInstallMissing does what :ToolsInstall did.
	-- cmd("ToolsInstallAll", function()
	-- 	M.install(nil, true)
	-- end, { desc = "Tools: install our copy of every tool" })
	cmd("ToolsInstallMissing", function()
		M.install(nil, true)
	end, { desc = "Tools: install only tools found nowhere (not ours, Mason's or the system's)" })
	cmd("ToolsUpdate", function(o)
		M.update(o.fargs)
	end, { nargs = "*", complete = complete, desc = "Tools: update our copies" })
	cmd("ToolsUninstall", function(o)
		M.uninstall(o.fargs)
	end, { nargs = "+", complete = complete, desc = "Tools: remove our copy" })
	cmd("ToolsLog", function()
		vim.cmd("split " .. vim.fn.fnameescape(util.log_file))
	end, { desc = "Tools: open the install log" })
end

return M
