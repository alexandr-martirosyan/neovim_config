local luasnip = require("alexander.plugins.LuaSnip.LuaSnip")

local M = {
	{
		-- Snippet engine used by blink.cmp (snippets.preset = "luasnip"). Moved out of plugins/nvim-cmp (2026-12-14).
		"L3MON4D3/LuaSnip",
		-- follow latest release.
		-- Pinned because the docs ask for it. On every update: check for a newer major version (or branch) and migrate.
		version = "v2.*", -- docs (and your original setting); LuaSnip
		-- install jsregexp (optional!).
		build = "make install_jsregexp",
		dependencies = { "rafamadriz/friendly-snippets" },
		opts = luasnip.opts,
		config = luasnip.config,
	},
}

return M
