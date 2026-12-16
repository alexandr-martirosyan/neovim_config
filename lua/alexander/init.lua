-- load the vim loader
if vim.loader then
	vim.loader.enable()
end

require("alexander.configs.options")
-- Own tool installer: puts its folder, then Mason's, at the front of the search path before any language server starts.
require("alexander.tools").setup()
require("alexander.configs.autocmds")
require("alexander.configs.diagnostics-commands")
require("alexander.configs.mappings")
require("alexander.configs.lazy")
