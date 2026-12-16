local copilot = require("alexander.plugins.copilot.copilot")
local blink_copilot = require("alexander.plugins.copilot.blink-copilot")

local M = {
	{
		"zbirenbaum/copilot.lua",
		cmd = { "Copilot" },
		event = { "InsertEnter" },
		opts = copilot.opts,
	},
	-- copilot-cmp (nvim-cmp removed (owner's request, 2026-12-14; backup: ~/nvim-backups/2026-12-14-nvim-cmp)); blink-copilot below replaces it.
	{
		-- Copilot source for blink.cmp
		"fang2hou/blink-copilot",
		dependencies = { "zbirenbaum/copilot.lua" },
		lazy = true,
		opts = blink_copilot.opts,
	},
}

return M
