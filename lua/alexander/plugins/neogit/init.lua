local neogit = require("alexander.plugins.neogit.neogit")

local M = {
	{
		"NeogitOrg/neogit",
		cmd = "Neogit",
		dependencies = {
			"nvim-lua/plenary.nvim", -- required
			-- "sindrets/diffview.nvim", -- optional - Diff integration
			-- diffview.nvim has had no change since Aug 2024; its maintained fork (same `diffview` module and commands,
			-- so Neogit's integration works unchanged) is diffview+. Version: its docs install releases (2026-12-14).
			{ "dlyongemallo/diffview-plus.nvim", version = "*" }, -- optional - Diff integration

			-- Only one of these is needed.
			"nvim-telescope/telescope.nvim", -- optional
			-- TODO: configure fzf-lua (own spec/keys); Neogit keeps using Telescope (integrations.fzf_lua = false)
			-- "ibhagwan/fzf-lua", -- optional
			-- Switched off until configured (owner's decision 2026-12-14; stays installed): unused, Neogit uses Telescope.
			{ "ibhagwan/fzf-lua", cond = false }, -- optional
		},
		keys = neogit.keys,
		opts = neogit.opts,
	},
}

return M
