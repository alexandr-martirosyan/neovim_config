-- Local AI servers for Avante and CodeCompanion (OpenAI-style API).
--
-- Entries are named after the tool, not the model: the model is read from the running server. Nothing is checked at
-- startup; every use asks the server (1 s limit, answer remembered for a few seconds), so a server started or
-- stopped while Neovim is open is picked up without a restart. Right before every request the server is asked again
-- (no cache), so only a model that is loaded at that moment is sent: oMLX / LM Studio load any model a request names,
-- and this config must never make them load one. Nothing usable → nothing is sent and the plugin shows its usual
-- error (nothing breaks).
--
--   omlx_vllm   oMLX and vLLM both default to port 8000 (whichever runs answers). oMLX lists every model on
--               disk and loads on demand, so only models its /v1/models/status reports as loaded are used;
--               vLLM has no such endpoint and serves just its one model (plain /v1/models)
--   llama_cpp   llama.cpp `llama-server` (also llamafile / llama-swap, same port 8080)
--   lm_studio   LM Studio; only models it reports as loaded are used (JIT would load a downloaded one)
--   auto_local  the first running tool above, or the one pinned with :LocalAI / <leader>il
--
-- Change a port here if you run a tool on another one.
local M = {}

M.tools = {
	{ id = "omlx_vllm", name = "oMLX / vLLM", url = "http://127.0.0.1:8000", loaded_api = "/v1/models/status" },
	{ id = "llama_cpp", name = "llama.cpp", url = "http://127.0.0.1:8080" },
	{ id = "lm_studio", name = "LM Studio", url = "http://127.0.0.1:1234", loaded_api = "/api/v0/models" },
}
M.auto_id = "auto_local"

local CACHE_SECONDS = 5
local cache = {} -- [id] = { time = ..., models = { ... } | false }
local pinned = nil -- tool id chosen with :LocalAI (nil = auto)
local chosen_model = {} -- [id] = model id chosen with :LocalAI

local by_id = {}
for _, tool in ipairs(M.tools) do
	by_id[tool.id] = tool
end

---@return boolean
function M.is_local(id)
	return id == M.auto_id or by_id[id] ~= nil
end

local function get_json(url)
	local ok, res = pcall(function()
		return vim.system({ "curl", "-s", "--max-time", "1", url }, { text = true }):wait()
	end)
	if not ok or res.code ~= 0 or not res.stdout or res.stdout == "" then
		return nil
	end
	local decoded, json = pcall(vim.json.decode, res.stdout)
	return decoded and type(json) == "table" and json or nil
end

-- Model kinds that can't chat (LM Studio `type`, oMLX `engine_type`; audio_* are matched by prefix).
local NOT_CHAT = { embedding = true, embeddings = true, reranker = true, decision = true }

local function is_loaded(model)
	return model.state == "loaded" or model.loaded == true or (type(model.status) == "table" and model.status.value == "loaded")
end

-- Model ids the server offers, loaded ones first; nil when the server isn't running.
local function fetch_models(tool)
	-- Servers that load models on demand: use only the loaded ones (LM Studio: data[].state, oMLX: models[].loaded).
	-- Skip helpers (oMLX draft models for speculative decoding are loaded next to the main model) and non-chat models;
	-- with several loaded chat models, the most recently used comes first (oMLX `last_access`, else server order).
	if tool.loaded_api then
		local json = get_json(tool.url .. tool.loaded_api)
		local list = json and (json.data or json.models)
		if type(list) == "table" then
			local found = {}
			for i, model in ipairs(list) do
				local kind = model.engine_type or model.type
				local chat = not (model.is_helper or model.realtime_voice or model.realtime_stt)
					and not (type(kind) == "string" and (NOT_CHAT[kind] or kind:match("^audio")))
				if (model.state == "loaded" or model.loaded == true) and chat and type(model.id) == "string" then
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
	local json = get_json(tool.url .. "/v1/models")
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

---Models of a running tool (cached for a few seconds, or asked again with `fresh`); nil when not running.
function M.models(tool, fresh)
	local entry = cache[tool.id]
	if fresh or not entry or os.time() - entry.time > CACHE_SECONDS then
		entry = { time = os.time(), models = fetch_models(tool) or false }
		cache[tool.id] = entry
	end
	return entry.models or nil
end

---Forget the cached answers (e.g. after a failed request) so the next use asks the servers again.
function M.forget()
	cache = {}
end

---The tool and model to use for `id` (a tool id or auto_local); nil when nothing usable is running.
---`current`: keep this model if it is still loaded. `fresh`: ask the server instead of using the cache.
function M.resolve(id, current, fresh)
	local candidates = M.tools
	if id == M.auto_id then
		candidates = pinned and { by_id[pinned] } or M.tools
	elseif by_id[id] then
		candidates = { by_id[id] }
	end
	for _, tool in ipairs(candidates) do
		local models = M.models(tool, fresh)
		if models and #models > 0 then
			for _, model in ipairs({ current, chosen_model[tool.id] }) do
				if vim.tbl_contains(models, model) then
					return tool, model
				end
			end
			return tool, models[1]
		end
	end
end

local function where(tool)
	return ("%s (%s)"):format(tool.name, tool.url:match(":%d+$"))
end

---One calm sentence saying why `id` can't be used right now.
function M.unavailable_message(id)
	local tools = id == M.auto_id and (pinned and { by_id[pinned] } or M.tools) or { by_id[id] }
	local names, idle = {}, nil
	for _, tool in ipairs(tools) do
		names[#names + 1] = where(tool)
		local models = M.models(tool)
		if models and #models == 0 and tool.loaded_api then
			idle = idle or tool
		end
	end
	if idle and #tools == 1 then
		return ("%s is running but has no model loaded; load one in %s first."):format(idle.name, idle.name)
	end
	return ("No local AI is running (checked %s)."):format(table.concat(names, ", "))
end

---Copilot login present (CodeCompanion's Copilot adapter reads it from ~/.config/github-copilot).
function M.copilot_available()
	local dir = vim.env.CODECOMPANION_TOKEN_PATH
		or ((vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config")) .. "/github-copilot")
	return vim.fn.filereadable(dir .. "/apps.json") == 1 or vim.fn.filereadable(dir .. "/hosts.json") == 1
end

local function notify(msg, level)
	vim.notify(msg, level or vim.log.levels.INFO, { title = "Local AI" })
end

---------------------------------------------------------------------------------------------------- Avante

---Provider entries for Avante's `providers` table (endpoint/model are filled in when one is chosen).
function M.avante_providers()
	local providers = {}
	for _, id in ipairs(vim.list_extend({ M.auto_id }, vim.tbl_map(function(t)
		return t.id
	end, M.tools))) do
		local tool = by_id[id] or M.tools[1]
		providers[id] = {
			__inherited_from = "openai",
			auth_type = "api_key", -- the `openai` entry uses the ChatGPT login; local servers need no key
			api_key_name = "cmd:echo local",
			endpoint = tool.url .. "/v1",
			model = "loaded-model", -- placeholder: the loaded model is filled in before every request
			timeout = 120000,
		}
	end
	return providers
end

---Avante reads a provider's model and address as fixed text and never asks the server, so right before every request
---to a local provider (Avante's request step, `avante.libs.rig_client.start`) the server is asked which model is
---loaded and that model and the address are filled in. Nothing loaded / not running → nothing is sent; Avante shows
---the error through its normal path (as when a request can't be built).
function M.hook_avante()
	local ok, rig = pcall(require, "avante.libs.rig_client")
	if not ok or type(rig.start) ~= "function" then
		return notify("Avante changed: local AI model check not installed (avante.libs.rig_client.start missing).", vim.log.levels.WARN)
	end
	local start = rig.start
	rig.start = function(provider, prompt_opts, handler_opts, ...)
		local providers = require("avante.providers")
		local id
		for _, name in ipairs(vim.list_extend({ M.auto_id }, vim.tbl_map(function(t)
			return t.id
		end, M.tools))) do
			if rawget(providers, name) == provider then
				id = name
				break
			end
		end
		if not id then
			return start(provider, prompt_opts, handler_opts, ...)
		end
		local current = provider.endpoint and provider.model or nil
		local tool, model = M.resolve(id, current, true)
		if not tool then
			handler_opts.on_stop({ reason = "error", error = M.unavailable_message(id) })
			return
		end
		provider.endpoint = tool.url .. "/v1"
		provider.model = model
		-- Don't send the ChatGPT entry's extras (reasoning_effort, 16k output limit) that local providers inherit.
		provider.extra_request_body = {}
		return start(provider, prompt_opts, handler_opts, ...)
	end
end

---------------------------------------------------------------------------------------------------- CodeCompanion

---Adapter factory for `adapters.http[id]` (its model comes from the running server). auto_local falls back to Copilot
---when no local server runs; with neither, CodeCompanion's request fails with its own error. Before every request
---(`handlers.setup`, run by CodeCompanion itself) the server is asked again: a model no longer loaded is replaced by the
---loaded one; nothing loaded → setup returns false and nothing is sent ("Failed to setup adapter").
function M.codecompanion_adapter(id)
	return function()
		local adapters = require("codecompanion.adapters")
		local tool, model = M.resolve(id)
		if not tool and id == M.auto_id and M.copilot_available() then
			return adapters.extend("copilot", {})
		end
		local server = tool or by_id[id] or M.tools[1]
		local base_setup = require("codecompanion.adapters.http.openai_compatible").handlers.setup
		local display = by_id[id] and by_id[id].name or "Local (auto)"
		return adapters.extend("openai_compatible", {
			name = id,
			formatted_name = tool and ("%s · %s"):format(display, tool.name) or display,
			env = { url = server.url, api_key = "local" },
			schema = {
				model = {
					default = model or "local-model",
					choices = function()
						return M.models(server) or {}
					end,
				},
			},
			handlers = {
				setup = function(self)
					local _, loaded = M.resolve(server.id, self.parameters and self.parameters.model, true)
					if not loaded then
						return false
					end
					self.parameters = self.parameters or {}
					self.parameters.model = loaded
					return base_setup(self)
				end,
			},
		})
	end
end

---------------------------------------------------------------------------------------------------- :LocalAI

---Pick which running tool auto_local uses this session (or go back to automatic).
function M.pick()
	M.forget()
	local items = { { id = nil, label = "Auto: first running tool" .. (pinned and "" or "  (current)") } }
	for _, tool in ipairs(M.tools) do
		local models = M.models(tool)
		local state = not models and "✗ not running"
			or (#models == 0 and "✗ no model loaded")
			or ("✓ " .. (chosen_model[tool.id] or models[1]) .. (#models > 1 and (" (+" .. (#models - 1) .. " more)") or ""))
		items[#items + 1] = { id = tool.id, label = ("%s  %s%s"):format(where(tool), state, pinned == tool.id and "  (current)" or "") }
	end
	vim.ui.select(items, {
		prompt = "Local AI for auto_local (CodeCompanion inline/cmd/background):",
		format_item = function(item)
			return item.label
		end,
	}, function(item)
		if not item then
			return
		end
		if not item.id then
			pinned = nil
			return notify("Local AI: automatic (first running tool).")
		end
		local tool = by_id[item.id]
		local models = M.models(tool)
		if not models or #models == 0 then
			return notify(M.unavailable_message(tool.id) .. " Keeping the current choice.", vim.log.levels.WARN)
		end
		local function use(model)
			pinned, chosen_model[tool.id] = tool.id, model
			notify(("Local AI: %s, model %s."):format(tool.name, model))
		end
		if #models == 1 then
			return use(models[1])
		end
		vim.ui.select(models, { prompt = tool.name .. " model:" }, function(model)
			if model then
				use(model)
			end
		end)
	end)
end

return M
