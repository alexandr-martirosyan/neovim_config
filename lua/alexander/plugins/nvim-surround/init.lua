local surround = require("alexander.plugins.nvim-surround.nvim-surround")

local M = {
	{
		-- Add / change / delete surrounding quotes, brackets and tags
		"kylechui/nvim-surround",
		-- version = "^4.0.0", -- docs
		-- No pin (Dec 2026): the docs call the pin optional ("omit to use `main` for the latest features").
		event = "VeryLazy",
		opts = surround.opts,
	},
}

return M
