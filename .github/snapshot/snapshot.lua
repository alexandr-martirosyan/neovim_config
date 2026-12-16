-- Behaviour snapshot of the whole config: every key mapping, command, option, autocommand, plugin spec (how and when
-- each plugin loads) and every plugin's resolved settings, plus the tool list. Run it before and after a change and
-- compare the two files: every difference is a change in behaviour (functions show as <fn>; what they do is tested by
-- .github/unit-test). Machine paths are replaced by <CONFIG> / <STATE>, so snapshots of two copies can be compared.
--
--   SNAPSHOT_OUT=before.txt XDG_STATE_HOME=<empty temp folder> XDG_CACHE_HOME=<empty temp folder> \
--     nvim --headless -c "luafile .github/snapshot/snapshot.lua"
--   (change something, then the same with SNAPSHOT_OUT=after.txt and two new empty folders)
--   diff before.txt after.txt          (Windows: fc before.txt after.txt)
--
-- The empty state and cache folders keep your history and plugins' small state files out of the comparison and
-- unchanged. (Headless Neovim never saves or restores sessions.) To snapshot a copy of the config
-- elsewhere, point XDG_CONFIG_HOME at the folder that contains its `nvim` folder.
-- Never outlive the caller, at most 5 minutes (.github/watchdog.lua).
dofile(
	vim.fs.joinpath(
		vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))),
		"watchdog.lua"
	)
).start(300)
local out = {}
local function add(s)
	out[#out + 1] = s
end

-- Stable text for any Lua value (functions → "<fn>", tables sorted by key).
local function dump(v, depth, seen)
	depth, seen = depth or 0, seen or {}
	local t = type(v)
	if t == "function" then
		return "<fn>"
	elseif t == "string" then
		return string.format("%q", v)
	elseif t ~= "table" then
		return tostring(v)
	end
	if seen[v] then
		return "<cycle>"
	end
	if depth > 8 then
		return "<deep>"
	end
	seen[v] = true
	local keys = vim.tbl_keys(v)
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, k in ipairs(keys) do
		parts[#parts + 1] = tostring(k) .. "=" .. dump(v[k], depth + 1, seen)
	end
	seen[v] = nil
	return "{" .. table.concat(parts, ",") .. "}"
end

local Config = require("lazy.core.config")

-- 1. Plugin specs (before loading, as lazy sees them)
add("## plugins")
local names = vim.tbl_keys(Config.spec.plugins)
table.sort(names)
for _, name in ipairs(names) do
	local p = Config.spec.plugins[name]
	local keys = {}
	for _, k in ipairs(type(p.keys) == "table" and p.keys or {}) do
		keys[#keys + 1] = type(k) == "table" and (dump(k.mode or "n") .. " " .. tostring(k[1]) .. " " .. tostring(k.desc))
			or tostring(k)
	end
	table.sort(keys)
	add(
		("%s | enabled=%s cond=%s lazy=%s version=%s branch=%s commit=%s pin=%s build=%s event=%s cmd=%s ft=%s deps=%s keys=%s main=%s priority=%s dir=%s"):format(
			name,
			dump(p.enabled),
			dump(p.cond),
			dump(p.lazy),
			dump(p.version),
			dump(p.branch),
			dump(p.commit),
			dump(p.pin),
			dump(p.build),
			dump(p.event),
			dump(p.cmd),
			dump(p.ft),
			dump(p.dependencies),
			table.concat(keys, "; "),
			dump(p.main),
			dump(p.priority),
			dump(p.dir)
		)
	)
end
-- (Config.spec.disabled is left out: lazy fills it in a different order each run — cond=false dependencies of a
-- cond=false plugin are sometimes listed, sometimes dropped; either way they never load.)

-- 2. Resolved opts of every plugin (functions shown as <fn>)
add("## opts")
local Plugin = require("lazy.core.plugin")
for _, name in ipairs(names) do
	local p = Config.plugins[name] or Config.spec.disabled[name]
	if p then
		local ok, opts = pcall(Plugin.values, p, "opts", false)
		add(name .. " = " .. (ok and dump(opts) or ("<error " .. tostring(opts) .. ">")))
	end
end

-- 3. Load everything, then record the editor state.
vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
pcall(vim.cmd, "Lazy load all")
vim.wait(2000)

add("## keymaps")
local maps = {}
for _, mode in ipairs({ "n", "x", "s", "o", "i", "c", "t" }) do
	for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
		maps[#maps + 1] = ("%s %s | rhs=%s fn=%s desc=%s expr=%s silent=%s noremap=%s nowait=%s"):format(
			mode,
			m.lhs,
			m.rhs or "",
			m.callback and "yes" or "no",
			m.desc or "",
			m.expr,
			m.silent,
			m.noremap,
			m.nowait
		)
	end
end
table.sort(maps)
vim.list_extend(out, maps)

add("## commands")
local cmds = {}
for name, c in pairs(vim.api.nvim_get_commands({})) do
	cmds[#cmds + 1] = ("%s nargs=%s complete=%s desc=%s"):format(
		name,
		c.nargs,
		type(c.complete) == "function" and "<fn>" or tostring(c.complete),
		c.definition
	)
end
table.sort(cmds)
vim.list_extend(out, cmds)

add("## options")
local opts = {}
for name, info in pairs(vim.api.nvim_get_all_options_info()) do
	if name ~= "shada" and name ~= "shadafile" then
		local ok, val = pcall(vim.api.nvim_get_option_value, name, {})
		if name == "runtimepath" or name == "packpath" then -- order follows lazy's load order (varies): compare sorted
			local parts = vim.split((val:gsub(vim.pesc(vim.fn.stdpath("config")), "<CONFIG>")), ",")
			-- "<plugin>/after" folders appear depending on load timing (catppuccin's varies run to run): leave them out.
			parts = vim.tbl_filter(function(dir)
				return not dir:match("/after$")
			end, parts)
			table.sort(parts)
			val = table.concat(parts, ",")
		end
		local text = name .. "=" .. (ok and dump(val) or "?") .. " (" .. info.scope .. ")"
		opts[#opts + 1] = vim.env.XDG_STATE_HOME and text:gsub(vim.pesc(vim.env.XDG_STATE_HOME), "<STATE>") or text
	end
end
table.sort(opts)
vim.list_extend(out, opts)

add("## autocmds")
local acs = {}
for _, a in ipairs(vim.api.nvim_get_autocmds({})) do
	acs[#acs + 1] = ("%s | %s | %s | %s"):format(a.group_name or "-", a.event, a.pattern or "", a.desc or "")
end
table.sort(acs)
vim.list_extend(out, acs)

add("## env")
add("PATH-prefix=" .. (vim.env.PATH or ""):gsub(":.*", ""))
add("tools.list=" .. dump(require("alexander.tools").list))

-- Paths that only say where this copy lives.
local config_dir = vim.fn.stdpath("config")
for i, line in ipairs(out) do
	out[i] = line:gsub(vim.pesc(config_dir), "<CONFIG>")
end

local path = vim.env.SNAPSHOT_OUT or "snapshot.txt"
vim.fn.writefile(out, path)
vim.cmd("qa!")
