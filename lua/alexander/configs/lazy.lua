local lazy_config = {
	defaults = {
		lazy = true,
		-- Version rule: each plugin uses what its own docs recommend (version/branch set in its spec);
		-- plugins whose docs give none follow their default branch (newest commit), as below.
		version = false,
	},
	-- Check for plugin updates in the background, but without a notification on every start: most
	-- plugins follow their newest commits, so there is almost always something new. `:Lazy` shows them.
	checker = { enabled = true, notify = false },
	install = { colorscheme = { "habamax" } },
	-- lazy stops every git/build process after `git.timeout` seconds (default 120). Avante now compiles its
	-- native libraries with cargo on each update; a full build took ~3 min on an M2 Max, so 120 s cut it off
	-- (Nov 2026). 15 min leaves room for slower machines; only a hung git command waits longer.
	git = { timeout = 900 },
	rocks = {
		-- hererocks = true, -- recommended if you do not have global installation of Lua 5.1.
		-- Off: no plugin here needs a Lua rock (image.nvim's `magick` rock is unused with processor = "magick_cli"),
		-- and hererocks would compile Lua 5.1 + luarocks on every new machine. Turn on again if a plugin needs a rock.
		enabled = false,
	},

	performance = {
		rtp = {
			disabled_plugins = {
				"2html_plugin",
				"tohtml",
				"getscript",
				"getscriptPlugin",
				"gzip",
				"logipat",
				"netrw",
				"netrwPlugin",
				"netrwSettings",
				"netrwFileHandlers",
				"matchit",
				"tar",
				"tarPlugin",
				"rrhelper",
				"spellfile_plugin",
				"vimball",
				"vimballPlugin",
				"zip",
				"zipPlugin",
				"tutor",
				"rplugin",
				"syntax",
				"synmenu",
				"optwin",
				"compiler",
				"bugreport",
				"ftplugin",
			},
		},
	},
}

-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
	local lazyrepo = "https://github.com/folke/lazy.nvim.git"
	local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
	if vim.v.shell_error ~= 0 then
		vim.api.nvim_echo({
			{ "Failed to clone lazy.nvim:\n", "ErrorMsg" },
			{ out, "WarningMsg" },
			{ "\nPress any key to exit..." },
		}, true, {})
		vim.fn.getchar()
		os.exit(1)
	end
end
vim.opt.rtp:prepend(lazypath)

-- Setup lazy.nvim
require("lazy").setup({ { import = "alexander.plugins" } }, lazy_config)
