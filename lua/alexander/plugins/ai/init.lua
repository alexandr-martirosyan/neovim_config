local avante = require("alexander.plugins.ai.avante.avante")
local codecompanion = require("alexander.plugins.ai.codecompanion.codecompanion")

local M = {
	-- Avante
	{
		"avante-corp/avante.nvim",
		-- build = vim.fn.has("win32") ~= 0 and "powershell -ExecutionPolicy Bypass -File Build.ps1 -BuildFromSource false"
		-- 	or "make",
		-- build = vim.fn.has("win32") ~= 0
		-- 		and ("powershell -ExecutionPolicy Bypass -File Build.ps1 -BuildFromSource " .. (vim.fn.executable("cargo") == 1 and "true" or "false"))
		-- 	or "make",
		-- Windows: avante/build-windows.ps1 compiles from source when Rust (cargo) is installed, as `make` does on
		-- macOS/Linux, inside the Visual Studio developer environment (Windows on ARM needs it for the ring / aws-lc
		-- crates). The README's prebuilt download comes from the last release, lags behind the newest code this config
		-- follows and lacks avante_llm (Dec 2026); it's only used without cargo. After installing Rust:
		-- `:Lazy build avante.nvim`.
		-- lazy runs this as `cmd.exe /c <string>` and libuv escapes inner quotes in a way cmd.exe doesn't undo, so the
		-- path carries no quotes; `:8` turns it into the short (8.3) form on Windows, which has no spaces.
		build = vim.fn.has("win32") ~= 0
				and ("powershell -NoProfile -ExecutionPolicy Bypass -File %s"):format(
					vim.fn.fnamemodify(
						vim.fs.joinpath(
							vim.fn.stdpath("config"),
							"lua",
							"alexander",
							"plugins",
							"ai",
							"avante",
							"build-windows.ps1"
						),
						":8"
					)
				)
			or "make",
		-- AI setup and native libraries load when a command/key is used.
		version = false,
		init = avante.init,
		keys = avante.keys,
		opts = avante.opts,
		config = avante.config,
		cmd = avante.cmd,
		dependencies = {
			{ "ColinKennedy/mega.cmdparse", dependencies = { "ColinKennedy/mega.logging" } },
			"nvim-lua/plenary.nvim",
			"MunifTanjim/nui.nvim",
			"nvim-treesitter/nvim-treesitter",
			"nvim-tree/nvim-web-devicons",
			"nvim-telescope/telescope.nvim",
			-- { "hrsh7th/nvim-cmp", cond = false }, -- replaced by blink.cmp; nvim-cmp removed (owner's request, 2026-12-14; backup: ~/nvim-backups/2026-12-14-nvim-cmp)
			-- Avante registers its @/#// sources with `require("cmp")`; blink.compat provides that API.
			"saghen/blink.cmp",
			"saghen/blink.compat",
			"MeanderingProgrammer/render-markdown.nvim",
			"HakonHarnes/img-clip.nvim",
		},
	},
	-- Code Companion
	{
		"olimorris/codecompanion.nvim",
		-- version = "^19.0.0", -- your original setting
		-- Pinned because the docs ask for it. On every update: check for a newer major version (or branch) and migrate.
		version = "^20.0.0", -- docs pin the current major (Dec 2026: v20, see MIGRATION_NOTES 8za)
		keys = codecompanion.keys,
		opts = codecompanion.opts,
		cmd = codecompanion.cmd,
		dependencies = {
			"nvim-lua/plenary.nvim",
			"nvim-treesitter/nvim-treesitter",
			-- TODO: configure mcphub: install the hub (build = "npm install -g mcp-hub@latest"),
			-- call require("mcphub").setup(), and add its CodeCompanion extension
			-- "ravitemer/mcphub.nvim",
			-- Switched off until configured (owner's decision 2026-12-14; stays installed): without setup it only loaded
			-- with every CodeCompanion start and did nothing.
			{ "ravitemer/mcphub.nvim", cond = false },
		},
	},
	{
		"MeanderingProgrammer/render-markdown.nvim",
		ft = { "markdown", "codecompanion", "Avante" },
		opts = {
			file_types = { "markdown", "codecompanion", "Avante" },
			-- NOTE: added 2026-12-27. Avante (since cb3b84f) writes its thinking as a `> [!THOUGHT]` callout instead
			-- of a "🤔 Thought content:" heading; without this entry render-markdown shows it as a plain quote with the
			-- raw "[!THOUGHT]" text. Same value as Avante's `require("avante.config").render_markdown_avante_config()`
			-- (its README's render-markdown section), copied here so that opening a Markdown file doesn't load Avante.
			-- To undo: delete `callout`.
			callout = {
				thought = {
					raw = "[!THOUGHT]",
					rendered = "Thought content 🤔 ",
					highlight = "RenderMarkdownSuccess",
					category = "github",
				},
			},
		},
	},
	{
		"HakonHarnes/img-clip.nvim",
		opts = {
			filetypes = {
				codecompanion = {
					prompt_for_file_name = false,
					template = "[Image]($FILE_PATH)",
					use_absolute_path = true,
				},
				Avante = {
					prompt_for_file_name = false,
					drag_and_drop = {
						insert_mode = true,
					},
					use_absolute_path = true,
				},
			},
		},
	},
	-- Other AI
}

return M
