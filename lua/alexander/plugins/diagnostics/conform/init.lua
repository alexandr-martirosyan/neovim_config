local M = {}

M.opts = {
	formatters_by_ft = {
		lua = { "stylua" },
		css = { "prettier" },
		html = { "prettier" },
		javascript = { "prettier" },
		typescript = { "prettier" },
		javascriptreact = { "prettier" },
		typescriptreact = { "prettier" },
		json = { "prettier" },
		jsonc = { "prettier" },
		-- Every file type in this config has a formatter (2026-12-14): Markdown and YAML through prettier too
		-- (settings: .prettierrc.json in the project, here the config folder).
		markdown = { "prettier" },
		yaml = { "prettier" },
		-- PowerShell: PSScriptAnalyzer through pwsh (formatters/psscriptanalyzer.lua; tools pwsh +
		-- powershell-editor-services)
		-- PowerShell starts slowly (0.3 s on the Mac, 0.8 s on the Surface's Ubuntu, more on Windows); conform gives up
		-- after 1 s by default.
		ps1 = { "psscriptanalyzer", timeout_ms = 15000 },
		python = { "black" },
		rust = { "rustfmt" },
		-- kulala-core's LSP does not provide formatting; use Conform's built-in kulala-fmt.
		http = { "kulala-fmt" },
		toml = { "tombi" },
		-- Use the "_" filetype to run formatters on filetypes that don't
		-- have other formatters configured.
		-- ["_"] = { "trim_whitespace" },
	},
	default_format_opts = {
		lsp_format = "fallback",
	},
	-- format_on_save = {
	--   -- These options will be passed to conform.format()
	--   timeout_ms = 500,
	--   lsp_format = "fallback",
	-- },
}

M.config = function(_, opts)
	local conform = require("conform")

	-- Load the existing per-formatter modules using Neovim runtime discovery.
	-- This searches your runtime path for the formatters folder
	local formatter_files =
		vim.api.nvim_get_runtime_file("lua/alexander/plugins/diagnostics/conform/formatters/*.lua", true)

	for _, filepath in ipairs(formatter_files) do
		-- Extract the filename (formatter name) without extension
		local formatter = vim.fn.fnamemodify(filepath, ":t:r")

		-- Require it safely
		conform.formatters[formatter] = require("alexander.plugins.diagnostics.conform.formatters." .. formatter)
	end

	conform.setup(opts)
end

-- Shows why <leader>fm didn't format. Added 2026-12-15: conform itself says only "Formatter failed", and only the first
-- time: while a formatter kept failing, every further press did nothing without a word. (conform gives no error when a
-- formatter crashes without an exit code, so that case still shows nothing.)
M.report = function(err)
	if err then
		vim.notify(err, vim.log.levels.WARN, { title = "Format" })
	end
end

M.keys = {
	{
		"<leader>fm",
		function()
			require("conform").format({
				lsp_format = "fallback",
				stop_after_first = true,
				quiet = true, -- M.report shows the messages
			}, M.report)
		end,
		mode = "n",
		desc = "General format file",
	},
}

return M
