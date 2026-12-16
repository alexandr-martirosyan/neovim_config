local ibl = require("alexander.plugins.indent-blankline.indent-blankline")

local M = {
	{
		"lukas-reineke/indent-blankline.nvim",
		main = "ibl",
		-- event = "BufEnter", -- your original
		-- BufEnter also fires for the start screen, neo-tree and other non-file buffers, so this loaded at every
		-- start; now it loads when a file is opened or created (2026-12-14).
		event = { "BufReadPost", "BufNewFile" },
		opts = ibl.opts,
	},
}

return M
