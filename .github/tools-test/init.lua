-- Minimal startup for the tool installer test (.github/workflows/tools-test.yml): only lua/alexander/tools.
vim.opt.rtp:prepend(vim.fn.getcwd())
require("alexander.tools").setup()
