-- Where tools come from. Each source is its own file with the same interface:
--
--   name                        "npm", "pypi", "github" (stored in the tool's receipt)
--   needs(tool)                 helper programs the source needs, e.g. { "npm" }
--   available(tool)             false when the source has nothing for this system
--   latest(tool, cb)            cb(version) or cb(nil, error): the newest version
--   install(tool, cb)           install the newest version into util.pkg_dir(tool);
--                               cb(nil, { version = …, bins = { [program] = path inside pkg_dir } }) or cb(error)
--   uninstall(tool, cb)         optional: extra cleanup before the tool's folder is deleted
--
-- A recipe in list.lua picks its source with a field of the same name (`npm = …`, `pypi = …`, `github = …`).
-- To add a source: create sources/<name>.lua with this interface and add the name to `order` below.
local M = {}

local order = { "npm", "pypi", "github" }

---The source of a recipe (the first source field it has).
function M.for_tool(tool)
	for _, name in ipairs(order) do
		if tool[name] then
			return require("alexander.tools.sources." .. name)
		end
	end
	error("tools: recipe '" .. tostring(tool.name) .. "' has no source (npm, pypi or github)")
end

return M
