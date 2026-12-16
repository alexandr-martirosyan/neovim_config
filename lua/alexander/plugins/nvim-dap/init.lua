local M = {
	{
		-- Debugger (Debug Adapter Protocol). Installed, not configured yet.
		-- TODO: configure nvim-dap (adapters + keymaps); then add a Telescope dap extension if wanted
		-- (Was a Telescope dependency until 2026-12-14; loads on first use now.)
		"mfussenegger/nvim-dap",
		lazy = true,
		-- Switched off until configured (owner's decision 2026-12-14; stays installed).
		cond = false,
	},
}

return M
