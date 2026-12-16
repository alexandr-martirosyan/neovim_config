local nvim_ufo = require("alexander.plugins.nvim-ufo.nvim-ufo")

local M = {
	{
		"kevinhwang91/nvim-ufo",
		dependencies = {
			"kevinhwang91/promise-async",
		},
		-- event = "BufEnter", -- your original
		-- BufEnter also fires for the start screen, neo-tree and other non-file buffers, so this loaded at every
		-- start; now it loads when a file is opened or created (2026-12-14).
		event = { "BufReadPost", "BufNewFile" },
		keys = nvim_ufo.keys,
		config = nvim_ufo.config,
	},
}

return M
