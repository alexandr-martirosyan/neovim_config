-- The :Tools window: every tool (sorted by name), where its copies are and which one Neovim uses, with keys to
-- install, update and remove our copies.
local util = require("alexander.tools.util")
local status = require("alexander.tools.status")
local operations = require("alexander.tools.operations")
local list = require("alexander.tools.list")

local M = {}

local header = {
	" Neovim uses: ours → Mason → system.   ✓ found  ✗ missing  – not available here",
	" i install ours   u update   x remove ours   I install all ours   M install missing   U update all",
	" l log   r refresh   q close",
	"",
}

local render -- set while the window is open

local function sorted_tools()
	local tools = vim.list_extend({}, list)
	table.sort(tools, function(a, b)
		return a.name < b.name
	end)
	return tools
end

local function line_for(tool)
	local st = status.status(tool)
	local available = status.available(tool)
	local parts = status.copies(st)
	for i = 2, #parts do
		parts[i] = parts[i] .. " (unused)" -- the first copy is the one Neovim uses
	end
	local icon = st.active and "✓" or (available and "✗" or "–")
	local missing = available and "missing" or "not available on this system (no build published)"
	return ("%s %-28s %s"):format(icon, tool.name, #parts > 0 and table.concat(parts, "  ·  ") or missing)
end

---Redraw the window if it is open (called after installs and updates).
function M.refresh()
	if render then
		render()
	end
end

function M.open()
	local tools = sorted_tools()
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	local width = math.min(120, vim.o.columns - 4)
	local height = math.min(#tools + #header + 1, vim.o.lines - 4)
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
	render = function()
		if not vim.api.nvim_buf_is_valid(buf) then
			render = nil
			return
		end
		local lines = vim.deepcopy(header)
		for _, tool in ipairs(tools) do
			lines[#lines + 1] = " " .. line_for(tool)
		end
		vim.bo[buf].modifiable = true
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
		vim.bo[buf].modifiable = false
	end
	render()
	vim.api.nvim_win_set_cursor(win, { #header + 1, 0 })

	local function map(key, fn)
		vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, silent = true })
	end
	-- Run `fn({ name })` for the tool under the cursor.
	local function on_tool(fn)
		return function()
			local tool = tools[vim.api.nvim_win_get_cursor(win)[1] - #header]
			if tool then
				fn({ tool.name })
			end
		end
	end
	map("i", on_tool(operations.install))
	map("u", on_tool(operations.update))
	map("x", on_tool(operations.uninstall))
	map("I", function()
		operations.install()
	end)
	map("M", function()
		operations.install(nil, true)
	end)
	map("U", function()
		operations.update()
	end)
	map("r", M.refresh)
	map("l", function()
		vim.cmd("close")
		vim.cmd("split " .. vim.fn.fnameescape(util.log_file))
	end)
	map("q", "<cmd>close<CR>")
	map("<Esc>", "<cmd>close<CR>")
end

return M
