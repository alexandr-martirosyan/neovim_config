local M = {}

M.ensure_installed = {
	-- lua
	"stylua",
	"lua-language-server",
	-- solidity
	"solhint",
	"nomicfoundation-solidity-language-server",
	-- rust
	"rust-analyzer",
	-- python
	"pyright",
	"flake8",
	"black",
	-- deno
	"deno",
	-- formatters
	"prettier",
	"eslint-lsp",
	-- js, ts
	"typescript-language-server",
	-- kulala rest service
	-- "kulala-fmt",
	-- Not from Mason (Nov 2026): the project moved to npm `@dont-be-evil-company/kulala-fmt`; Mason's package
	-- (old `@mistweaverco` name, stuck at 4.5.3) can't download its engine. Installed with
	-- `npm i -g @dont-be-evil-company/kulala-fmt` (updated by `npm update -g`); conform finds it on PATH.
	-- spell
	"typos-lsp",
	-- docker
	"dockerfile-language-server",
	"hadolint",
	-- zk
	"circom-lsp",
	-- toml
	"tombi",
}

-- Installing a package does not silently opt its LSP into every project.
M.servers = {
	"lua_ls",
	"solidity_ls_nomicfoundation",
	"rust_analyzer",
	"pyright",
	"denols",
	"eslint",
	-- "ts_ls", -- typescript-language-server: needs TypeScript ≤ 6 (no tsserver in TypeScript 7)
	"tsc", -- TypeScript 7's own language server (installed by lua/alexander/tools: `typescript`)
	"typos_lsp",
	"dockerls",
	"tombi",
	-- PowerShell (2026-12-14): Editor Services from the config's own installer, run by pwsh (lspconfig/powershell_es.lua)
	"powershell_es",
}
M.enable_circom = false -- Keep the custom server opt-in.

return M
