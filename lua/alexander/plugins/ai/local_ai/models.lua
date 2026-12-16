-- Asking the servers which models are loaded, and choosing the server + model for a request.
--
-- Nothing is checked at startup; every use asks the server (1 s limit, 3 s for another computer; answer remembered for
-- a few seconds), so a server started or stopped while Neovim is open is picked up without a restart. Right before every
-- request the server is asked again (`fresh`), so only a model that is loaded at that moment is sent: oMLX / LM Studio
-- load any model a request names, and this config must never make them load one.
local servers = require("alexander.plugins.ai.local_ai.servers")
local hosts = require("alexander.plugins.ai.local_ai.hosts")

local M = {}

local CACHE_SECONDS = 5
local cache = {} -- ["<host>|<server>"] = { time = ..., models = { ... } | false }
local cache_generation = hosts.generation -- hosts/keys changed since → forget the cache

local pinned = nil -- server id chosen with :LocalAI for auto_local (nil = automatic)
local chosen = {} -- [server id] = model id chosen with :LocalAI

---GET `url` and decode its JSON (nil on any failure). The only place that talks to a server; tests replace it.
---The key goes to curl on stdin (`-H @-`), so it never shows in the process list.
function M.get_json(url, key)
	local args = { "curl", "-s", "--max-time", servers.on_this_computer(url) and "1" or "3", url }
	if key then
		vim.list_extend(args, { "-H", "@-" })
	end
	local ok, res = pcall(function()
		return vim.system(args, { text = true, stdin = key and ("Authorization: Bearer " .. key) or nil }):wait()
	end)
	if not ok or res.code ~= 0 or not res.stdout or res.stdout == "" then
		return nil
	end
	local decoded, json = pcall(vim.json.decode, res.stdout)
	return decoded and type(json) == "table" and json or nil
end

-- Model kinds that can't chat (LM Studio `type`, oMLX `engine_type`; audio_* are matched by prefix).
local NOT_CHAT = { embedding = true, embeddings = true, reranker = true, decision = true }

-- LM Studio: state = "loaded"; oMLX: loaded = true; llama.cpp router / llama-swap: status.value = "loaded".
local function is_loaded(model)
	return model.state == "loaded"
		or model.loaded == true
		or (type(model.status) == "table" and model.status.value == "loaded")
end

-- Model ids the server offers, loaded ones first; nil when the server isn't reachable.
local function fetch_models(place, server)
	local base = servers.url(place, server)
	if not base then
		return nil
	end
	local key = hosts.key_for(place)
	-- Servers that load models on demand: use only the loaded ones (LM Studio: data[].state, oMLX: models[].loaded).
	-- Skip helpers (oMLX draft models for speculative decoding are loaded next to the main model) and non-chat models;
	-- with several loaded chat models, the most recently used comes first (oMLX `last_access`, else server order).
	if server.loaded_api then
		local json = M.get_json(base .. server.loaded_api, key)
		local list = json and (json.data or json.models)
		if type(list) == "table" then
			local found = {}
			for i, model in ipairs(list) do
				local kind = model.engine_type or model.type
				local chat = not (model.is_helper or model.realtime_voice or model.realtime_stt)
					and not (type(kind) == "string" and (NOT_CHAT[kind] or kind:match("^audio")))
				if is_loaded(model) and chat and type(model.id) == "string" then
					found[#found + 1] = { id = model.id, used = tonumber(model.last_access) or 0, order = i }
				end
			end
			table.sort(found, function(x, y)
				if x.used ~= y.used then
					return x.used > y.used
				end
				return x.order < y.order
			end)
			return vim.tbl_map(function(m)
				return m.id
			end, found)
		end
	end
	local json = M.get_json(base .. "/v1/models", key)
	if not (json and type(json.data) == "table") then
		return nil
	end
	local loaded, rest = {}, {}
	for _, model in ipairs(json.data) do
		if type(model.id) == "string" then
			table.insert(is_loaded(model) and loaded or rest, model.id)
		end
	end
	return vim.list_extend(loaded, rest)
end

---Models of `server` on host `place` (cached for a few seconds, or asked again with `fresh`); nil when not reachable.
function M.list(place, server, fresh)
	if cache_generation ~= hosts.generation then
		cache, cache_generation = {}, hosts.generation
	end
	local slot = place.name .. "|" .. server.id
	local entry = cache[slot]
	if fresh or not entry or os.time() - entry.time > CACHE_SECONDS then
		entry = { time = os.time(), models = fetch_models(place, server) or false }
		cache[slot] = entry
	end
	return entry.models or nil
end

---Forget the cached answers so the next use asks the servers again.
function M.forget()
	cache = {}
end

---Pin the server auto_local uses (and that server's model); nil = automatic again.
function M.pin(server_id, model)
	pinned = server_id
	if server_id then
		chosen[server_id] = model
	end
end

---The pinned server id (nil = automatic) and the model chosen for `server_id`.
function M.pinned()
	return pinned
end

function M.chosen(server_id)
	return chosen[server_id]
end

-- Servers to try for an id: auto_local tries all (or the pinned one), a server id just itself.
local function servers_for(id)
	if id == servers.auto_id then
		return pinned and { servers.by_id[pinned] } or servers.list
	end
	return { servers.by_id[id] or servers.list[1] }
end

---Server, model and host to use for `id` (a server id or auto_local); nil when nothing usable is reachable.
---`current`: keep this model if it is still loaded. `fresh`: ask the servers instead of using the cache.
function M.resolve(id, current, fresh)
	for _, place in ipairs(hosts.places()) do
		for _, server in ipairs(servers_for(id)) do
			local models = servers.url(place, server) and M.list(place, server, fresh)
			if models and #models > 0 then
				for _, model in ipairs({ current, chosen[server.id] }) do
					if vim.tbl_contains(models, model) then
						return server, model, place
					end
				end
				return server, models[1], place
			end
		end
	end
end

---"llama.cpp (:8080)" for this computer, "llama.cpp on mac (mac:8080)" for another host.
function M.where(place, server)
	local url = servers.url(place, server) or "?"
	if place == hosts.this_computer then
		return ("%s (%s)"):format(server.name, url:match(":%d+$") or url)
	end
	return ("%s on %s (%s)"):format(server.name, place.name, (url:gsub("^%a+://", "")))
end

---One calm sentence saying why `id` can't be used right now.
function M.unavailable_message(id)
	local checked, idle = {}, nil
	for _, place in ipairs(hosts.places()) do
		for _, server in ipairs(servers_for(id)) do
			if servers.url(place, server) then
				checked[#checked + 1] = M.where(place, server)
				local models = M.list(place, server)
				if models and #models == 0 and server.loaded_api then
					idle = idle or M.where(place, server)
				end
			end
		end
	end
	if idle and #checked == 1 then
		return ("%s is running but has no model loaded; load one there first."):format(idle)
	end
	return ("No local AI is reachable (checked %s)."):format(table.concat(checked, ", "))
end

return M
