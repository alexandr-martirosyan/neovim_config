-- PowerShell language server (Editor Services), from the config's own installer (tools `powershell-editor-services`
-- and `pwsh`). Added 2026-12-14.
local util = require("alexander.tools.util")

-- Windows: start our pwsh.exe itself, not its start script (pwsh.cmd). Neovim stops only the process it started, so the
-- server kept running after Neovim had closed. (Elsewhere the start script turns into pwsh.)
local windows_pwsh = vim.fs.joinpath(util.pkg_dir({ name = "pwsh" }), "pwsh.exe")

return {
	-- The folder of the unpacked PowerShellEditorServices.zip (nvim-lspconfig starts it from there with pwsh).
	bundle_path = util.pkg_dir({ name = "powershell-editor-services" }),
	-- When Neovim quits it asks the server to stop and doesn't wait (exit_timeout = false). PowerShell's server sometimes
	-- ignores that and kept running after Neovim had closed (Mac and Surface). Now Neovim waits up to 1 s, then stops it
	-- (a normal stop takes about 0.2 s; right after the server has started it ignores the request, so the whole wait passes).
	exit_timeout = 1000,
	shell = util.is_win and vim.uv.fs_stat(windows_pwsh) and windows_pwsh or nil, -- (nil: `pwsh` on the search path)
	-- nvim-lspconfig builds this server's start command itself (a function), so the config can't see which program it
	-- needs: `program` tells mason-lspconfig/init.lua (enable_found) to start the server only where pwsh is installed.
	program = "pwsh",
}
