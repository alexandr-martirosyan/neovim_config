-- Where the servers run: this computer, plus the hosts listed in local-ai.json in this config folder.
--
-- local-ai.json is git-ignored (host names, links and keys never go into the public repo) but travels with the config
-- folder to your other machines. No file → this computer only, so a fresh copy of the config needs no settings.
-- Format: local-ai.example.json. A host is one of:
--   { "name": "mac", "address": "<name or IP>" }                    every server on its usual port there
--   { "name": "tunnel", "url": "https://…", "tool": "lm_studio" }   one server at a link (`tool` says which kind,
--                                                                   so its loaded-model check is used)
--   { "name": "lab", "urls": { "llama_cpp": "http://…", "lm_studio": "http://…" } }
-- plus optionally "api_key" (stays in this local file) or "api_key_env" (name of an environment variable).
-- Edit from Neovim: :LocalAI host add / remove / edit. Which host: "auto" (default: this computer, then each listed host
-- in order — the first with a loaded model wins) or one picked with :LocalAI host; each machine remembers its own pick
-- in Neovim's state folder. :LocalAI key enters a key for this session only.
local servers = require("alexander.plugins.ai.local_ai.servers")
local json = require("alexander.util.json")

local M = {}

M.settings_file = vim.fs.joinpath(vim.fn.stdpath("config"), "local-ai.json")
M.choice_file = vim.fs.joinpath(vim.fn.stdpath("state"), "local-ai-host.json")
M.this_computer = { name = "local", address = "127.0.0.1" }

-- Goes up whenever hosts, the host choice or a key change; models.lua then drops what it remembered.
M.generation = 0
local function changed()
	M.generation = M.generation + 1
end

local session_keys = {} -- [host name] = key typed with :LocalAI key (memory only)

local function valid_host(h)
	if type(h) ~= "table" or type(h.name) ~= "string" or not h.name:match("^[%w_.-]+$") then
		return false
	end
	if h.name == "local" or h.name == "auto" then
		return false
	end
	if type(h.url) == "string" then
		return servers.by_id[h.tool] ~= nil -- a link must say which server it is
	end
	return type(h.address) == "string" or type(h.urls) == "table"
end

local settings = { stamp = false, hosts = {} }

---The hosts from local-ai.json (re-read when the file changes).
function M.list()
	local stat = vim.uv.fs_stat(M.settings_file)
	local stamp = stat and (stat.mtime.sec .. ":" .. stat.mtime.nsec .. ":" .. stat.size) or nil
	if stamp == settings.stamp then
		return settings.hosts
	end
	local data = stat and json.read(M.settings_file)
	local hosts, skipped = {}, {}
	if stat and not data then
		servers.notify(
			"local-ai.json isn't valid JSON; using this computer only (:LocalAI host edit).",
			vim.log.levels.WARN
		)
	end
	for i, h in ipairs(data and type(data.hosts) == "table" and data.hosts or {}) do
		if valid_host(h) then
			hosts[#hosts + 1] = h
		else
			skipped[#skipped + 1] = tostring(type(h) == "table" and h.name or i)
		end
	end
	if #skipped > 0 then
		servers.notify(
			"local-ai.json: skipped host(s) " .. table.concat(skipped, ", ") .. " (see local-ai.example.json).",
			vim.log.levels.WARN
		)
	end
	settings = { stamp = stamp, hosts = hosts }
	return hosts
end

---The host called `name` ("local" = this computer), or nil.
function M.find(name)
	if name == "local" then
		return M.this_computer
	end
	for _, h in ipairs(M.list()) do
		if h.name == name then
			return h
		end
	end
end

local mode = nil -- "auto" | "local" | host name; nil until read from the state file

---"auto", "local" or a host name (a removed host falls back to auto).
function M.mode()
	if mode == nil then
		local data = json.read(M.choice_file)
		mode = data and type(data.host) == "string" and data.host or "auto"
	end
	if mode ~= "auto" and not M.find(mode) then
		return "auto"
	end
	return mode
end

---Remember the host choice on this machine.
function M.save_mode(new)
	mode = new
	-- Not remembered (but used this session) if the state folder can't be created or written.
	pcall(vim.fn.mkdir, vim.fs.dirname(M.choice_file), "p")
	pcall(json.write, M.choice_file, { host = new })
	changed()
end

---Hosts to try, in order.
function M.places()
	local current = M.mode()
	if current == "auto" then
		return vim.list_extend({ M.this_computer }, M.list())
	end
	return { M.find(current) }
end

---Key for a host: typed this session > "api_key" in the file > the variable named by "api_key_env" > none.
function M.key_for(place)
	local key = session_keys[place.name] or place.api_key
	if not key and type(place.api_key_env) == "string" then
		key = vim.env[place.api_key_env]
	end
	return type(key) == "string" and key ~= "" and key or nil
end

---Use `key` for host `name` until Neovim closes (never saved).
function M.set_session_key(name, key)
	session_keys[name] = key
	changed()
end

-- Rewrites local-ai.json: one host per line, other top-level fields kept; only you can read it (it may hold keys).
local function write_settings(data)
	local lines = { "{" }
	for key, value in pairs(data) do
		if key ~= "hosts" then
			lines[#lines + 1] = ("  %s: %s,"):format(vim.json.encode(key), vim.json.encode(value))
		end
	end
	lines[#lines + 1] = '  "hosts": ['
	local hosts = data.hosts or {}
	for i, h in ipairs(hosts) do
		lines[#lines + 1] = "    " .. vim.json.encode(h) .. (i < #hosts and "," or "")
	end
	lines[#lines + 1] = "  ]"
	lines[#lines + 1] = "}"
	vim.fn.writefile(lines, M.settings_file)
	if vim.fn.has("win32") == 0 then
		vim.uv.fs_chmod(M.settings_file, 384) -- 0600
	end
end

local function raw_settings()
	local data = json.read(M.settings_file) or {}
	data.hosts = type(data.hosts) == "table" and data.hosts or {}
	return data
end

---Add (or replace) a host: `target` is a name/IP, or a link (then `tool` says which server it is).
function M.add(name, target, tool)
	local entry = { name = name }
	if target:match("^%a[%w+.-]*://") then
		entry.url, entry.tool = target, tool
	else
		entry.address = target
	end
	if not valid_host(entry) then
		return servers.notify(
			"Can't add that host: use a simple name (not local/auto) and, for a link, a tool: omlx_vllm, llama_cpp or lm_studio.",
			vim.log.levels.WARN
		)
	end
	local data = raw_settings()
	local replaced = false
	for i, h in ipairs(data.hosts) do
		if type(h) == "table" and h.name == name then
			for _, field in ipairs({ "api_key", "api_key_env" }) do
				entry[field] = h[field] -- keep its key settings
			end
			data.hosts[i], replaced = entry, true
		end
	end
	if not replaced then
		data.hosts[#data.hosts + 1] = entry
	end
	write_settings(data)
	changed()
	servers.notify(("Local AI host %s %s: %s."):format(name, replaced and "updated" or "added", target))
end

function M.remove(name)
	local data = raw_settings()
	local kept = vim.tbl_filter(function(h)
		return not (type(h) == "table" and h.name == name)
	end, data.hosts)
	if #kept == #data.hosts then
		return servers.notify("No host named " .. name .. ".", vim.log.levels.WARN)
	end
	data.hosts = kept
	write_settings(data)
	changed()
	servers.notify("Local AI host " .. name .. " removed.")
end

---Open local-ai.json (created with an empty list if missing).
function M.edit()
	if not vim.uv.fs_stat(M.settings_file) then
		write_settings({ hosts = {} })
	end
	vim.cmd.edit(vim.fn.fnameescape(M.settings_file))
end

return M
