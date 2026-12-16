local gitsigns = require("alexander.plugins.gitsigns.gitsigns")

local M = {
	{
		"lewis6991/gitsigns.nvim",
		-- event = "BufEnter", -- your original
		-- BufEnter also fires for the start screen, neo-tree and other non-file buffers, so this loaded at every
		-- start; now it loads when a file is opened or created (2026-12-14).
		event = { "BufReadPost", "BufNewFile" },
		keys = gitsigns.keys,
		opts = gitsigns.opts,
	},
}

return M
