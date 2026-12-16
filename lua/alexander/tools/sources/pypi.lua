-- PyPI (Python tools): `uv tool install`, with uv's tool folder and bin folder inside our tools folder; the newest
-- release and its supported Python range come from PyPI's JSON page. Interface: see sources/init.lua.
local util = require("alexander.tools.util")

local M = { name = "pypi" }

local function uv_env(tool)
	return { UV_TOOL_DIR = vim.fs.joinpath(util.root, "uv"), UV_TOOL_BIN_DIR = vim.fs.joinpath(util.pkg_dir(tool), "bin") }
end

-- The installed version, as `uv tool list` reports it ("<package> v<version>" at the start of a line; other lines
-- list the programs, and another package's name may end with this one's).
local function installed_version(tool, cb)
	util.run({ "uv", "tool", "list" }, { env = uv_env(tool) }, function(res)
		for line in (res.stdout or ""):gmatch("[^\r\n]+") do
			local version = line:match("^" .. vim.pesc(tool.pypi) .. " v([%w%.%-%+]+)")
			if version then
				return cb(version)
			end
		end
		cb(nil)
	end)
end

function M.needs()
	return { "uv" }
end

function M.available()
	return true
end

-- The newest release and the Python versions it supports, from PyPI's JSON page:
-- cb(version, requires_python) or cb(nil, nil, error).
local function release_info(tool, cb)
	util.run({ "curl", "-fsSL", "https://pypi.org/pypi/" .. tool.pypi .. "/json" }, {}, function(res)
		local ok, data = pcall(vim.json.decode, res.stdout or "")
		local info = ok and type(data) == "table" and data.info or nil
		if not (info and info.version) then
			return cb(nil, nil, res.code ~= 0 and util.first_line(res) or "no release found on PyPI")
		end
		local requires = info.requires_python
		cb(info.version, type(requires) == "string" and requires ~= "" and requires or nil)
	end)
end

function M.latest(tool, cb)
	release_info(tool, function(version, _, err)
		cb(version, err)
	end)
end

-- Install exactly the newest release, with a Python it supports (`--python` takes its requires-python range; uv
-- picks an installed Python in that range or downloads one). Without this, uv resolves against its default Python
-- and quietly falls back to an old release when the newest one doesn't support that Python yet (markitdown on
-- Python 3.15 got 0.0.2 instead of 0.1.10, Dec 2026).
function M.install(tool, cb)
	vim.fn.mkdir(util.pkg_dir(tool), "p")
	release_info(tool, function(version, requires_python)
		local args = { "uv", "tool", "install", "--force", "--upgrade" }
		if requires_python then
			vim.list_extend(args, { "--python", requires_python })
		end
		args[#args + 1] = version and (tool.pypi .. "==" .. version) or tool.pypi -- PyPI unreachable: uv's own choice
		util.run(args, { env = uv_env(tool) }, function(res)
			if res.code ~= 0 then
				return cb("uv tool install failed: " .. util.first_line(res))
			end
			installed_version(tool, function(installed)
				local bins = {}
				for _, bin in ipairs(tool.bins) do
					bins[bin] = "bin/" .. bin .. (util.is_win and ".exe" or "")
				end
				cb(nil, { version = installed or version or "?", bins = bins })
			end)
		end)
	end)
end

-- uv keeps the tool's environment in its own folder (tools/uv); remove it there too.
function M.uninstall(tool, cb)
	util.run({ "uv", "tool", "uninstall", tool.pypi }, { env = uv_env(tool) }, function()
		cb()
	end)
end

return M
