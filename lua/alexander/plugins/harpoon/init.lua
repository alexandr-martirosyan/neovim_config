local harpoon = require("alexander.plugins.harpoon.harpoon")

local M = {
	{
		"ThePrimeagen/harpoon",
		keys = harpoon.keys,
		-- Pinned because the docs ask for it. On every update: check for a newer major version (or branch) and migrate.
		branch = "harpoon2",
		dependencies = { "nvim-lua/plenary.nvim", "nvim-telescope/telescope.nvim" },
		config = harpoon.config,
	},
}

return M
