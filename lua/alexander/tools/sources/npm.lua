-- npm (JavaScript tools): `npm install --prefix packages/<name> <package>@latest`; the version comes from the first
-- package's package.json. Interface: see sources/init.lua.
local util = require("alexander.tools.util")

local M = { name = "npm" }

function M.needs()
	return { "npm" }
end

function M.available()
	return true
end

function M.latest(tool, cb)
	util.run({ "npm", "view", tool.npm[1], "version" }, {}, function(res)
		cb(res.code == 0 and vim.trim(res.stdout) or nil, res.code ~= 0 and util.first_line(res) or nil)
	end)
end

-- Installs into a fresh folder next to the current copy and swaps it in only when npm succeeded (a failed update keeps
-- the working copy). The start scripts npm writes in node_modules/.bin point to their package by relative path, so
-- the moved folder works.
function M.install(tool, cb)
	local dir = util.pkg_dir(tool)
	local tmp = dir .. ".new"
	vim.fn.delete(tmp, "rf")
	vim.fn.mkdir(tmp, "p")
	local args = { "npm", "install", "--prefix", tmp, "--no-fund", "--no-audit", "--loglevel=error" }
	for _, pkg in ipairs(tool.npm) do
		args[#args + 1] = pkg .. "@latest"
	end
	util.run(args, {}, function(res)
		if res.code ~= 0 then
			vim.fn.delete(tmp, "rf")
			return cb("npm install failed: " .. util.first_line(res))
		end
		local meta = util.read_json(vim.fs.joinpath(tmp, "node_modules", tool.npm[1], "package.json")) or {}
		local swapped, err = util.swap_in(tmp, dir)
		if not swapped then
			return cb(err)
		end
		local bins = {}
		for _, bin in ipairs(tool.bins) do
			bins[bin] = "node_modules/.bin/" .. bin .. (util.is_win and ".cmd" or "")
		end
		cb(nil, { version = meta.version or "?", bins = bins })
	end)
end

return M
