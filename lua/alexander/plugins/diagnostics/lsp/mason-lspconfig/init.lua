local M = {}

-- mason-lspconfig only enables servers that Mason installed. Servers installed by the config's own installer
-- (lua/alexander/tools) or found on the system are enabled here: every approved server whose program is found.
-- Also called after :ToolsInstall, so new servers start without a restart.
M.enable_found = function()
	for _, server in ipairs(M.enabled or {}) do
		local config = vim.lsp.config[server]
		local cmd = config and config.cmd
		-- A start command built by a function (nvim-lspconfig, e.g. powershell_es) names no program; the server's file in
		-- lspconfig/ can name it with `program` (then it must be installed), else the server is enabled as before.
		local program = type(cmd) == "table" and cmd[1] or (type(cmd) == "function" and config.program)
		if (type(cmd) == "function" and not program) or (program and vim.fn.executable(program) == 1) then
			vim.lsp.enable(server)
		end
	end
end

M.config = function()
	local settings = require("alexander.plugins.diagnostics.lsp.mason.settings")
	local lsp = require("alexander.plugins.diagnostics.lsp.lspconfig")
	local enabled = {}

	for _, server in ipairs(settings.servers) do
		if not lsp.disabled_servers[server] then
			local module = "alexander.plugins.diagnostics.lsp.lspconfig." .. server
			if #vim.api.nvim_get_runtime_file("lua/" .. module:gsub("%.", "/") .. ".lua", false) > 0 then
				-- Configuration errors should be visible, not mistaken for absent overrides.
				vim.lsp.config(server, require(module))
			end
			table.insert(enabled, server)
		end
	end

	-- This bridge is the single owner of activation for installed, approved servers.
	-- It also enables newly installed servers without restarting Neovim.
	require("mason-lspconfig").setup({ ensure_installed = {}, automatic_enable = enabled })
	M.enabled = enabled
	M.enable_found()

	if settings.enable_circom and not lsp.disabled_servers["circom-lsp"] then
		vim.lsp.config("circom-lsp", require("alexander.plugins.diagnostics.lsp.lspconfig.circom-lsp"))
		vim.lsp.enable("circom-lsp")
	end
end

return M
