-- Tools the config installs itself (see `lua/alexander/tools/init.lua`, `:Tools`, `:checkhealth alexander.tools`).
--
-- One entry per tool. Fields:
--   name     shown in `:Tools`, used by `:ToolsInstall <name>`
--   bins     programs the tool provides (the first one is used to find existing copies); {} for a module without
--            programs (e.g. PowerShell Editor Services): it counts as installed when its files are there
--   purpose  short description
--   mason    Mason's package name (to show Mason's copy; Mason is the second choice after ours)
--   verify   true: a copy found on the system only counts if `<bin> --version` runs successfully
--   env      { [darwin|linux|win] = { NAME = "value" } }: environment variables set when the tool starts
--   one source:
--     npm    = { "package", ... }   JavaScript tools: `npm install` into the tool's own folder
--     pypi   = "package"            Python tools: `uv tool install` into the tools folder
--     github = { repo = "owner/repo", assets = { [platform] = { file = ..., bin = ... } } }
--              native programs: the official release file. Platforms: darwin_arm64, darwin_x64, linux_x64,
--              linux_arm64, win_x64, win_arm64 (Linux entries may add _gnu/_musl; the plain one is the fallback);
--              `any` = one download for every system.
--              `{version}` is the release tag, `{v}` the tag without a leading "v". `bin` is the program's
--              path inside the unpacked file (for a plain program file, it's the file itself).
--
-- To add a tool: add an entry here, then `:ToolsInstall <name>`.
return {
	-- Circom (zero-knowledge circuits; the server is switched off in the config: mason/settings.lua enable_circom)
	{
		name = "circom-lsp",
		bins = { "circom-lsp" },
		purpose = "Circom language server",
		mason = "circom-lsp",
		github = {
			repo = "rubydusa/circom-lsp",
			assets = {
				-- Only Intel builds: Apple Silicon uses darwin_x64 through Rosetta 2 (automatic fallback).
				darwin_x64 = { file = "circom-lsp-macos", bin = "circom-lsp" },
				linux_x64 = { file = "circom-lsp-linux", bin = "circom-lsp" },
				win_x64 = { file = "circom-lsp-windows", bin = "circom-lsp.exe" },
			},
		},
	},
	-- Docker
	{
		name = "dockerfile-language-server",
		bins = { "docker-langserver" },
		purpose = "Dockerfile language server",
		mason = "dockerfile-language-server",
		npm = { "dockerfile-language-server-nodejs" },
	},
	{
		name = "hadolint",
		bins = { "hadolint" },
		purpose = "Dockerfile linter",
		mason = "hadolint",
		github = {
			repo = "hadolint/hadolint",
			assets = {
				darwin_arm64 = { file = "hadolint-macos-arm64", bin = "hadolint-macos-arm64" },
				darwin_x64 = { file = "hadolint-macos-x86_64", bin = "hadolint-macos-x86_64" },
				linux_x64 = { file = "hadolint-linux-x86_64", bin = "hadolint-linux-x86_64" },
				linux_arm64 = { file = "hadolint-linux-arm64", bin = "hadolint-linux-arm64" },
				win_x64 = { file = "hadolint-windows-x86_64.exe", bin = "hadolint-windows-x86_64.exe" },
			},
		},
	},
	-- HTTP files (Kulala)
	{
		name = "kulala-fmt",
		bins = { "kulala-fmt" },
		purpose = ".http file formatter",
		npm = { "@dont-be-evil-company/kulala-fmt" },
	},
	-- JavaScript / TypeScript
	{
		name = "deno",
		bins = { "deno" },
		purpose = "Deno runtime and language server",
		mason = "deno",
		github = {
			repo = "denoland/deno",
			assets = {
				darwin_arm64 = { file = "deno-aarch64-apple-darwin.zip", bin = "deno" },
				darwin_x64 = { file = "deno-x86_64-apple-darwin.zip", bin = "deno" },
				linux_x64 = { file = "deno-x86_64-unknown-linux-gnu.zip", bin = "deno" },
				linux_arm64 = { file = "deno-aarch64-unknown-linux-gnu.zip", bin = "deno" },
				win_x64 = { file = "deno-x86_64-pc-windows-msvc.zip", bin = "deno.exe" },
				win_arm64 = { file = "deno-aarch64-pc-windows-msvc.zip", bin = "deno.exe" }, -- native since 2.9.9 (Dec 2026)
			},
		},
	},
	{
		name = "eslint-lsp",
		bins = { "vscode-eslint-language-server" },
		purpose = "ESLint language server",
		mason = "eslint-lsp",
		npm = { "vscode-langservers-extracted" },
	},
	{
		name = "prettier",
		bins = { "prettier" },
		purpose = "JS/TS/CSS/HTML formatter",
		mason = "prettier",
		npm = { "prettier" },
	},
	-- TypeScript 7 (native) has its own language server (`tsc --lsp`, nvim-lspconfig server `tsc`). It no longer ships
	-- tsserver, which typescript-language-server needs, so that one is kept only as a commented fallback.
	{
		name = "typescript",
		bins = { "tsc" },
		purpose = "TypeScript compiler and language server",
		npm = { "typescript" },
	},
	-- {
	-- 	name = "typescript-language-server",
	-- 	bins = { "typescript-language-server" },
	-- 	purpose = "TypeScript/JavaScript language server (needs TypeScript ≤ 6)",
	-- 	mason = "typescript-language-server",
	-- 	npm = { "typescript-language-server", "typescript@6" },
	-- },
	-- Lua
	{
		name = "lua-language-server",
		bins = { "lua-language-server" },
		purpose = "Lua language server",
		mason = "lua-language-server",
		github = {
			repo = "LuaLS/lua-language-server",
			assets = {
				darwin_arm64 = { file = "lua-language-server-{version}-darwin-arm64.tar.gz", bin = "bin/lua-language-server" },
				darwin_x64 = { file = "lua-language-server-{version}-darwin-x64.tar.gz", bin = "bin/lua-language-server" },
				linux_x64 = { file = "lua-language-server-{version}-linux-x64.tar.gz", bin = "bin/lua-language-server" },
				linux_arm64 = { file = "lua-language-server-{version}-linux-arm64.tar.gz", bin = "bin/lua-language-server" },
				win_x64 = { file = "lua-language-server-{version}-win32-x64.zip", bin = "bin/lua-language-server.exe" },
			},
		},
	},
	{
		name = "stylua",
		bins = { "stylua" },
		purpose = "Lua formatter",
		mason = "stylua",
		github = {
			repo = "JohnnyMorganz/StyLua",
			assets = {
				darwin_arm64 = { file = "stylua-macos-aarch64.zip", bin = "stylua" },
				darwin_x64 = { file = "stylua-macos-x86_64.zip", bin = "stylua" },
				linux_x64 = { file = "stylua-linux-x86_64-musl.zip", bin = "stylua" },
				linux_arm64 = { file = "stylua-linux-aarch64.zip", bin = "stylua" },
				win_x64 = { file = "stylua-windows-x86_64.zip", bin = "stylua.exe" },
				win_arm64 = { file = "stylua-windows-aarch64.zip", bin = "stylua.exe" }, -- native since 2.7.0 (Dec 2026)
			},
		},
	},
	-- Markdown conversion (CodeCompanion 20+: `/fetch` and the fetch_webpage tool run `markitdown <url>`)
	{
		name = "markitdown",
		bins = { "markitdown" },
		purpose = "Web pages and files to Markdown (CodeCompanion /fetch)",
		pypi = "markitdown",
	},
	-- PowerShell (.ps1: language server and formatter; Editor Services runs in pwsh)
	{
		name = "powershell-editor-services",
		bins = {}, -- PowerShell modules, no program; nvim-lspconfig's powershell_es starts it with pwsh
		purpose = "PowerShell language server + formatter (PSScriptAnalyzer)",
		mason = "powershell-editor-services",
		github = {
			repo = "PowerShell/PowerShellEditorServices",
			assets = {
				any = { file = "PowerShellEditorServices.zip", bin = "PowerShellEditorServices/Start-EditorServices.ps1" },
			},
		},
	},
	{
		name = "pwsh",
		bins = { "pwsh" },
		purpose = "PowerShell 7 (runs the PowerShell language server and formatter)",
		-- Without the system package libicu (Ubuntu doesn't always have it) PowerShell stops at once. This makes it run
		-- without: only country-specific rules (dates, sorting) are left out, which formatting doesn't need.
		env = { linux = { DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = "1" } },
		github = {
			repo = "PowerShell/PowerShell",
			assets = {
				darwin_arm64 = { file = "powershell-{v}-osx-arm64.tar.gz", bin = "pwsh" },
				darwin_x64 = { file = "powershell-{v}-osx-x64.tar.gz", bin = "pwsh" },
				linux_x64_musl = { file = "powershell-{v}-linux-musl-x64.tar.gz", bin = "pwsh" },
				linux_x64 = { file = "powershell-{v}-linux-x64.tar.gz", bin = "pwsh" },
				linux_arm64 = { file = "powershell-{v}-linux-arm64.tar.gz", bin = "pwsh" },
				win_x64 = { file = "PowerShell-{v}-win-x64.zip", bin = "pwsh.exe" },
				win_arm64 = { file = "PowerShell-{v}-win-arm64.zip", bin = "pwsh.exe" },
			},
		},
	},
	-- Python
	{ name = "black", bins = { "black" }, purpose = "Python formatter", mason = "black", pypi = "black" },
	{ name = "flake8", bins = { "flake8" }, purpose = "Python linter", mason = "flake8", pypi = "flake8" },
	{
		name = "pyright",
		bins = { "pyright-langserver", "pyright" },
		purpose = "Python language server",
		mason = "pyright",
		npm = { "pyright" },
	},
	-- Rust
	{
		name = "rust-analyzer",
		bins = { "rust-analyzer" },
		purpose = "Rust language server",
		mason = "rust-analyzer",
		-- rustup puts a stand-in rust-analyzer in ~/.cargo/bin that fails unless the component is added; a system copy
		-- only counts if `rust-analyzer --version` works.
		verify = true,
		github = {
			repo = "rust-lang/rust-analyzer",
			assets = {
				darwin_arm64 = { file = "rust-analyzer-aarch64-apple-darwin.gz", bin = "rust-analyzer" },
				darwin_x64 = { file = "rust-analyzer-x86_64-apple-darwin.gz", bin = "rust-analyzer" },
				linux_x64_musl = { file = "rust-analyzer-x86_64-unknown-linux-musl.gz", bin = "rust-analyzer" },
				linux_x64 = { file = "rust-analyzer-x86_64-unknown-linux-gnu.gz", bin = "rust-analyzer" },
				linux_arm64 = { file = "rust-analyzer-aarch64-unknown-linux-gnu.gz", bin = "rust-analyzer" },
				win_x64 = { file = "rust-analyzer-x86_64-pc-windows-msvc.zip", bin = "rust-analyzer.exe" },
				win_arm64 = { file = "rust-analyzer-aarch64-pc-windows-msvc.zip", bin = "rust-analyzer.exe" },
			},
		},
	},
	-- Solidity
	{ name = "solhint", bins = { "solhint" }, purpose = "Solidity linter", mason = "solhint", npm = { "solhint" } },
	{
		name = "solidity-language-server",
		bins = { "nomicfoundation-solidity-language-server" },
		purpose = "Solidity language server",
		mason = "nomicfoundation-solidity-language-server",
		npm = { "@nomicfoundation/solidity-language-server" },
	},
	-- Spelling
	{
		name = "codespell",
		bins = { "codespell" },
		purpose = "Spell checker (command line)",
		mason = "codespell",
		pypi = "codespell",
	},
	{
		name = "typos-lsp",
		bins = { "typos-lsp" },
		purpose = "Spell checker language server",
		mason = "typos-lsp",
		github = {
			repo = "tekumara/typos-lsp",
			assets = {
				darwin_arm64 = { file = "typos-lsp-{version}-aarch64-apple-darwin.tar.gz", bin = "typos-lsp" },
				darwin_x64 = { file = "typos-lsp-{version}-x86_64-apple-darwin.tar.gz", bin = "typos-lsp" },
				linux_x64 = { file = "typos-lsp-{version}-x86_64-unknown-linux-musl.tar.gz", bin = "typos-lsp" },
				linux_arm64 = { file = "typos-lsp-{version}-aarch64-unknown-linux-musl.tar.gz", bin = "typos-lsp" },
				-- The Windows zips keep the program in the build folder.
				win_x64 = {
					file = "typos-lsp-{version}-x86_64-pc-windows-msvc.zip",
					bin = "target/x86_64-pc-windows-msvc/release/typos-lsp.exe",
				},
				win_arm64 = {
					file = "typos-lsp-{version}-aarch64-pc-windows-msvc.zip",
					bin = "target/aarch64-pc-windows-msvc/release/typos-lsp.exe",
				},
			},
		},
	},
	-- TOML
	{
		name = "tombi",
		bins = { "tombi" },
		purpose = "TOML language server and formatter",
		mason = "tombi",
		github = {
			repo = "tombi-toml/tombi",
			assets = {
				darwin_arm64 = {
					file = "tombi-cli-{v}-aarch64-apple-darwin.tar.gz",
					bin = "tombi-cli-{v}-aarch64-apple-darwin/tombi",
				},
				darwin_x64 = {
					file = "tombi-cli-{v}-x86_64-apple-darwin.tar.gz",
					bin = "tombi-cli-{v}-x86_64-apple-darwin/tombi",
				},
				linux_x64 = {
					file = "tombi-cli-{v}-x86_64-unknown-linux-musl.tar.gz",
					bin = "tombi-cli-{v}-x86_64-unknown-linux-musl/tombi",
				},
				linux_arm64 = {
					file = "tombi-cli-{v}-aarch64-unknown-linux-musl.tar.gz",
					bin = "tombi-cli-{v}-aarch64-unknown-linux-musl/tombi",
				},
				win_x64 = { file = "tombi-cli-{v}-x86_64-pc-windows-msvc.zip", bin = "tombi.exe" },
				win_arm64 = { file = "tombi-cli-{v}-aarch64-pc-windows-msvc.zip", bin = "tombi.exe" },
			},
		},
	},
}
