-- Where a tool is available — our copy, Mason's, the system's — and which one Neovim uses (ours → Mason → system).
-- Reads only; never changes anything.
local util = require("alexander.tools.util")
local platform = require("alexander.tools.platform")
local sources = require("alexander.tools.sources")

local M = {}

---Our copy's receipt ({ source, version, bins }) or nil when we have none.
function M.receipt(tool)
	return util.read_json(vim.fs.joinpath(util.pkg_dir(tool), "receipt.json"))
end

local function mason_version(tool)
	if not tool.mason then
		return nil
	end
	local r = util.read_json(vim.fs.joinpath(util.mason_root, "packages", tool.mason, "mason-receipt.json"))
	local id = r and r.source and r.source.id
	return id and id:match("@([^@]+)$") or nil
end

-- Whether a program runs (`--version` exits 0); remembered for the session.
local works_cache = {}
local function works(path)
	if works_cache[path] == nil then
		local ok, res = pcall(function()
			return vim.system({ path, "--version" }, { text = true, timeout = 5000 }):wait()
		end)
		works_cache[path] = ok and res.code == 0
	end
	return works_cache[path]
end

---False when the tool's source has nothing for this system (e.g. circom-lsp on Linux ARM).
function M.available(tool)
	return sources.for_tool(tool).available(tool)
end

---@return { own: table|nil, mason: { path: string, version: string|nil }|nil, system: string|nil, broken: string|nil, active: "ours"|"Mason"|"system"|nil }
function M.status(tool)
	local name = tool.bins[1]
	if not name then
		-- A module (no program, e.g. PowerShell Editor Services): ours when its files are installed; no other copies.
		local receipt = M.receipt(tool)
		return { own = receipt, active = receipt and "ours" or nil }
	end
	local receipt = M.receipt(tool)
	local own = receipt and platform.find_in(util.bin, name) and receipt or nil
	local mason = platform.find_in(util.mason_bin, name)
	local system = platform.find_in(util.system_path or vim.env.PATH, name)
	local broken
	if system and tool.verify and not works(system) then
		broken, system = system, nil -- e.g. rustup's stand-in without the component
	end
	return {
		own = own,
		mason = mason and { path = mason, version = mason_version(tool) } or nil,
		system = system,
		broken = broken,
		active = own and "ours" or mason and "Mason" or system and "system" or nil,
	}
end

---Where the copies are, the one Neovim uses first: "ours 1.2 (npm)", "Mason 1.1", "system ~/bin/x".
---@return string[]
function M.copies(st)
	local parts = {}
	if st.own then
		parts[#parts + 1] = ("ours %s (%s)"):format(st.own.version, st.own.source)
	end
	if st.mason then
		parts[#parts + 1] = "Mason" .. (st.mason.version and (" " .. st.mason.version) or "")
	end
	if st.system then
		parts[#parts + 1] = "system " .. vim.fn.fnamemodify(st.system, ":~")
	end
	return parts
end

return M
