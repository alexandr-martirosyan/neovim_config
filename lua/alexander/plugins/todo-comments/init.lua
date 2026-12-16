local todocomments = require("alexander.plugins.todo-comments.todo-comments")

local M = {
	{
		"folke/todo-comments.nvim",
		-- event = "BufEnter", -- your original
		-- BufEnter also fires for the start screen, neo-tree and other non-file buffers, so this loaded at every
		-- start; now it loads when a file is opened or created (2026-12-14).
		event = { "BufReadPost", "BufNewFile" },
		dependencies = { "nvim-lua/plenary.nvim" },
		keys = todocomments.keys,
		opts = todocomments.opts,
	},
}

return M
