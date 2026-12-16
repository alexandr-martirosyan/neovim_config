local autopairs = require("alexander.plugins.nvim-autopairs.nvim-autopairs")

local M = {
	{
		-- autopairing of (){}[] etc. Moved out of plugins/nvim-cmp (2026-12-14).
		"windwp/nvim-autopairs",
		event = "InsertEnter",
		-- Only needed for the nvim-cmp confirm hook; blink.cmp adds brackets itself.
		-- dependencies = { { "hrsh7th/nvim-cmp", cond = false } }, -- nvim-cmp removed (owner's request, 2026-12-14; backup: ~/nvim-backups/2026-12-14-nvim-cmp)
		opts = autopairs.opts,
		config = autopairs.config,
	},
}

return M
