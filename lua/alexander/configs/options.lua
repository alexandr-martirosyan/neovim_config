-------------------------------------- NvChad ------------------------------------------

local opt = vim.opt
local o = vim.o
local g = vim.g

-- Set these before plugin specs and provider detection run.
g.mapleader = " "
g.maplocalleader = "\\"
o.termguicolors = true

-------------------------------------- options ------------------------------------------
o.laststatus = 3
o.showmode = false

o.clipboard = "unnamedplus"
-- WSL: Neovim would pick xclip (WSLg sets DISPLAY), whose clipboard syncs with Windows unreliably. Use Neovim's
-- built-in win32yank entry instead (win32yank.exe comes with Neovim for Windows and is on WSL's PATH), so copy and
-- paste go straight to Windows. macOS keeps pbcopy, native Windows already uses win32yank.
-- Sessions not started from Windows Terminal (e.g. SSH) don't get the Windows PATH, so also look in Neovim for
-- Windows' install folder and add it to Neovim's search path.
if vim.fn.has("wsl") == 1 then
	local yank_dir = "/mnt/c/Program Files/Neovim/bin"
	if vim.fn.executable("win32yank.exe") == 0 and vim.fn.executable(yank_dir .. "/win32yank.exe") == 1 then
		vim.env.PATH = vim.env.PATH .. ":" .. yank_dir
	end
	if vim.fn.executable("win32yank.exe") == 1 then
		vim.g.clipboard = "win32yank"
	end
end
o.cursorline = true
o.cursorlineopt = "number"

-- Indenting
o.expandtab = true
o.shiftwidth = 2
o.smartindent = true
o.tabstop = 2
o.softtabstop = 2

opt.fillchars = {
	eob = " ",
	-- Thick window separators (same characters colorful-winsep uses for the focused window)
	vert = "┃",
	horiz = "━",
	horizup = "┻",
	horizdown = "┳",
	vertleft = "┫",
	vertright = "┣",
	verthoriz = "╋",
}
o.ignorecase = true
o.smartcase = true
o.mouse = "a"

-- Numbers
o.number = true
o.numberwidth = 2
o.ruler = false

-- disable nvim intro
opt.shortmess:append("sI")

o.signcolumn = "yes"
o.splitbelow = true
o.splitright = true
o.timeoutlen = 400
o.undofile = true

-- interval for writing swap file to disk, also used by gitsigns
o.updatetime = 250

-- go to previous/next line with h,l,left arrow and right arrow
-- when cursor reaches end/beginning of line
opt.whichwrap:append("<>[]hl")

-- Allow project-local config files
opt.exrc = true
-- Prevent unsafe commands in local configs
opt.secure = true

-- disable some default providers
g.loaded_node_provider = 0
g.loaded_python3_provider = 0
g.loaded_perl_provider = 0
g.loaded_ruby_provider = 0

-- -- add binaries installed by mason.nvim to path
-- local is_windows = vim.fn.has "win32" ~= 0
-- local sep = is_windows and "\\" or "/"
-- local delim = is_windows and ";" or ":"
-- vim.env.PATH = table.concat({ vim.fn.stdpath "data", "mason", "bin" }, sep) .. delim .. vim.env.PATH

-------------------------------------- User ------------------------------------------

vim.filetype.add({
	extension = {
		["circom"] = "circom",
		["http"] = "http",
	},
})

-- some options
o.relativenumber = true
o.wrap = false
-- o.spelllang = "en_us"
-- o.spell = true

opt.pumheight = 12 -- Limit the popup menu height to 12 rows
opt.equalalways = false

-- remove "l" foldopen functionality
vim.opt.foldopen:remove("hor")
