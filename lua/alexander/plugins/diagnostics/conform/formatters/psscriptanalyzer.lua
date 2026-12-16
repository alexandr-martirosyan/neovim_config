-- PowerShell (.ps1) formatter: PSScriptAnalyzer's Invoke-Formatter (default settings, the same as the PowerShell
-- language server uses), run by PowerShell 7. Both come from the config's tool installer: `pwsh` and
-- `powershell-editor-services` (which bundles PSScriptAnalyzer). Added 2026-12-14.
local function bundle()
	return require("alexander.tools.util").pkg_dir({ name = "powershell-editor-services" })
end

local M = {
	command = "pwsh",
	args = function()
		local module = vim.fs.joinpath(bundle(), "PSScriptAnalyzer"):gsub("'", "''")
		return {
			"-NoLogo",
			"-NoProfile",
			"-NonInteractive",
			"-Command",
			"[Console]::InputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); "
				.. ("Import-Module '%s'; "):format(module)
				-- A file with mixed line ends (\n and \r\n) makes Invoke-Formatter fail: give it one kind.
				.. "$text = [Console]::In.ReadToEnd() -replace '\\r?\\n', [Environment]::NewLine; "
				.. "[Console]::Out.Write((Invoke-Formatter -ScriptDefinition $text))",
		}
	end,
	stdin = true,
	-- Only when the module is installed (:ToolsInstall powershell-editor-services); otherwise conform skips it.
	condition = function()
		return vim.uv.fs_stat(vim.fs.joinpath(bundle(), "PSScriptAnalyzer")) ~= nil
	end,
}

return M
