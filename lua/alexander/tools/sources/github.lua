-- GitHub releases (native programs): the newest release's file for this system, downloaded with curl and unpacked
-- into packages/<name>. Nothing is compiled. Interface: see sources/init.lua.
local util = require("alexander.tools.util")
local platform = require("alexander.tools.platform")

local M = { name = "github" }

---The recipe's download entry for this system ({ file = …, bin = … }), or nil if there is none. `any`: one download
---for every system (e.g. a PowerShell module).
local function asset_for(tool)
	for _, key in ipairs(platform.keys()) do
		if tool.github.assets[key] then
			return tool.github.assets[key]
		end
	end
	return tool.github.assets.any
end

-- Fill in `{version}` (the release tag) and `{v}` (the tag without a leading "v").
local function expand(text, tag)
	local plain = tag:gsub("^v", "")
	return (text
		:gsub("{version}", function()
			return tag
		end)
		:gsub("{v}", function()
			return plain
		end))
end

---------------------------------------------------------------------------------------------------- unpacking

-- On Windows use the built-in tar.exe (bsdtar, also unpacks .zip). A GNU tar earlier on the search path (Git for
-- Windows' Unix tools) reads "C:" in a path as a network host and fails.
local function tar_program()
	if util.is_win then
		local builtin = (vim.env.SystemRoot or "C:\\Windows") .. "\\System32\\tar.exe"
		if vim.fn.executable(builtin) == 1 then
			return builtin
		end
	end
	return "tar"
end

-- The program that unpacks `file` on this system (nil: nothing to unpack).
local function unpacker(file)
	if file:match("%.tar%.gz$") or file:match("%.tgz$") then
		return "tar"
	elseif file:match("%.zip$") then
		return (platform.platform()) == "linux" and "unzip" or "tar" -- bsdtar (macOS, Windows 10+) unpacks zip files
	elseif file:match("%.gz$") then
		return "gzip"
	end
end

-- Unpack `file` into `dir`; cb(err) or cb(nil, path) where path is the unpacked program for a single-file download.
local function unpack_file(file, dir, cb)
	local function done(res, what)
		if res.code ~= 0 then
			return cb(what .. " failed: " .. util.first_line(res))
		end
		os.remove(file)
		cb()
	end
	local program = unpacker(file)
	if program == "tar" then
		local flags = file:match("%.zip$") and "-xf" or "-xzf"
		util.run({ tar_program(), flags, file, "-C", dir }, {}, function(res)
			done(res, "tar")
		end)
	elseif program == "unzip" then
		util.run({ "unzip", "-oq", file, "-d", dir }, {}, function(res)
			done(res, "unzip")
		end)
	elseif program == "gzip" then
		util.run({ "gzip", "-df", file }, {}, function(res)
			if res.code ~= 0 then
				return cb("gzip failed: " .. util.first_line(res))
			end
			cb(nil, (file:gsub("%.gz$", ""))) -- the unpacked file keeps the name without .gz
		end)
	else
		cb(nil, file) -- a plain program file (renamed to the recipe's `bin` if that differs)
	end
end

---------------------------------------------------------------------------------------------------- interface

function M.needs(tool)
	local asset = asset_for(tool)
	local list = { "curl" }
	local program = asset and unpacker(asset.file)
	if program then
		list[#list + 1] = program
	end
	return list
end

---False when a tool publishes no build for this system (e.g. circom-lsp on Linux ARM).
function M.available(tool)
	return asset_for(tool) ~= nil
end

-- Newest release tag from the redirect of github.com/<repo>/releases/latest (to .../releases/tag/<tag>). Not the
-- GitHub API: that allows only 60 requests an hour per address without login (shared on VPNs and CI machines).
function M.latest(tool, cb)
	local url = "https://github.com/" .. tool.github.repo .. "/releases/latest"
	util.run(
		{ "curl", "-sSIL", "-o", util.is_win and "NUL" or "/dev/null", "-w", "%{url_effective}", url },
		{},
		function(res)
			local tag = res.code == 0 and (res.stdout or ""):match("/releases/tag/([^/%s]+)%s*$")
			if not tag then
				return cb(nil, "GitHub: no release found for " .. tool.github.repo .. " (" .. util.first_line(res) .. ")")
			end
			cb(tag)
		end
	)
end

function M.install(tool, cb)
	local asset = asset_for(tool)
	if not asset then
		return cb("no download for this system (" .. table.concat(platform.keys(), " / ") .. ")")
	end
	M.latest(tool, function(tag, err)
		if not tag then
			return cb(err)
		end
		local file = expand(asset.file, tag)
		local rel = expand(asset.bin, tag)
		local url = ("https://github.com/%s/releases/download/%s/%s"):format(tool.github.repo, tag, file)
		local dir = util.pkg_dir(tool)
		-- Download and unpack next to the current copy; it is swapped in only when complete.
		local tmp = dir .. ".new"
		vim.fn.delete(tmp, "rf")
		vim.fn.mkdir(tmp, "p")
		local download = vim.fs.joinpath(tmp, file)
		util.run({ "curl", "-fL", "--retry", "2", "-o", download, url }, {}, function(res)
			if res.code ~= 0 then
				return cb("download failed: " .. util.first_line(res))
			end
			unpack_file(download, tmp, function(unpack_err, unpacked)
				if unpack_err then
					return cb(unpack_err)
				end
				local target = vim.fs.joinpath(tmp, rel)
				if unpacked and unpacked ~= target then
					vim.uv.fs_rename(unpacked, target)
				end
				if not vim.uv.fs_stat(target) then
					return cb("program not found in the download: " .. rel)
				end
				if not util.is_win then
					vim.uv.fs_chmod(target, 493) -- 0755
				end
				local swapped, swap_err = util.swap_in(tmp, dir)
				if not swapped then
					return cb(swap_err)
				end
				-- (a module has no program: no start script; `rel` only proved the download is complete)
				cb(nil, { version = tag, bins = tool.bins[1] and { [tool.bins[1]] = rel } or {} })
			end)
		end)
	end)
end

return M
