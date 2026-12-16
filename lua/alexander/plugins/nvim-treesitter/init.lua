local treesitter = require("alexander.plugins.nvim-treesitter.nvim-treesitter")

local M = {
	{
		"nvim-treesitter/nvim-treesitter",
		-- Pinned because the docs ask for it. On every update: check for a newer major version (or branch) and migrate.
		branch = "main",
		lazy = false, -- current upstream does not support lazy loading
		build = treesitter.build,
		opts = treesitter.opts,
		config = treesitter.config,
	},
}

return M
