local illuminate = require("alexander.plugins.illuminate.vim-illuminate")

local M = {
	{
		"RRethy/vim-illuminate",
		-- event = "BufEnter", -- your original
		-- BufEnter also fires for the start screen, neo-tree and other non-file buffers, so this loaded at every
		-- start; now it loads when a file is opened or created (2026-12-14).
		event = { "BufReadPost", "BufNewFile" },
		keys = illuminate.keys,
		config = illuminate.config,
	},
}

return M
