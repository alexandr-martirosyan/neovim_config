-- PowerShell support: the conform formatter (diagnostics/conform/formatters/psscriptanalyzer.lua) and the language
-- server settings (diagnostics/lsp/lspconfig/powershell_es.lua). The real run (pwsh + PSScriptAnalyzer) is checked by
-- the whole-config test; here only this config's own logic, without PowerShell.
local FORMATTER = "alexander.plugins.diagnostics.conform.formatters.psscriptanalyzer"
local SERVER = "alexander.plugins.diagnostics.lsp.lspconfig.powershell_es"

describe("PowerShell", function()
	it("formats .ps1 files with PSScriptAnalyzer from the installed Editor Services", function()
		local dir = T.tmpdir()
		T.env("NVIM_TOOLS_DIR", dir)
		T.fresh(FORMATTER, "alexander.tools")
		local f = require(FORMATTER)
		T.eq({ f.command, f.stdin }, { "pwsh", true })
		T.ok(not f.condition(), "not installed: conform skips it")
		local bundle = dir .. "/packages/powershell-editor-services"
		vim.fn.mkdir(bundle, "p")
		T.ok(not f.condition(), "without the formatter's module: skipped too")
		vim.fn.mkdir(bundle .. "/PSScriptAnalyzer", "p")
		T.ok(f.condition(), "installed")
		local args = f.args()
		T.eq(vim.list_slice(args, 1, 4), { "-NoLogo", "-NoProfile", "-NonInteractive", "-Command" })
		T.has(args[5], "Import-Module '" .. bundle .. "/PSScriptAnalyzer'; ")
		T.has(args[5], "$text = [Console]::In.ReadToEnd() -replace '\\r?\\n', [Environment]::NewLine; ")
		T.has(args[5], "Invoke-Formatter -ScriptDefinition $text")
		T.has(args[5], "[Text.UTF8Encoding]::new($false)")
		-- a quote in the folder name doesn't break the command
		T.env("NVIM_TOOLS_DIR", dir .. "/it's")
		T.fresh(FORMATTER, "alexander.tools")
		T.has(require(FORMATTER).args()[5], "Import-Module '" .. dir .. "/it''s/packages/")
	end)

	it("gives PowerShell more time than conform's 1 s", function()
		local ps1 = require("alexander.plugins.diagnostics.conform").opts.formatters_by_ft.ps1
		T.eq(ps1[1], "psscriptanalyzer")
		T.ok(ps1.timeout_ms >= 10000)
	end)

	it("starts the language server from the installed bundle, only where pwsh is installed", function()
		local dir = T.tmpdir()
		T.env("NVIM_TOOLS_DIR", dir)
		T.fresh(SERVER, "alexander.tools")
		local util = require("alexander.tools.util")
		local function settings(is_win)
			T.stub(util, "is_win", is_win)
			package.loaded[SERVER] = nil
			return require(SERVER)
		end
		local expected = {
			bundle_path = vim.fs.joinpath(dir, "packages/powershell-editor-services"),
			program = "pwsh",
			exit_timeout = 1000, -- stopped by force if it ignores Neovim's request to stop
		}
		T.eq(settings(true), expected) -- pwsh isn't our copy: the one on the search path
		-- Windows: pwsh.exe itself, so that it stops with Neovim
		local exe = T.write(vim.fs.joinpath(dir, "packages/pwsh/pwsh.exe"), "")
		T.eq(settings(false), expected)
		expected.shell = exe
		T.eq(settings(true), expected)
	end)
end)
