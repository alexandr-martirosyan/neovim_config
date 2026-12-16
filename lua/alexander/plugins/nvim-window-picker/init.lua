local nvim_window_picker = require("alexander.plugins.nvim-window-picker.nvim-window-picker")

local M = {
	{
		"s1n7ax/nvim-window-picker",
		name = "window-picker",
		event = "VeryLazy",
		-- Pinned because the docs ask for it. On every update: check for a newer major version (or branch) and migrate.
		version = "2.*", -- docs (and your original setting)
		opts = nvim_window_picker.opts,
	},
}

return M
