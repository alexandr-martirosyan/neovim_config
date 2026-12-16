-- Local AI in Avante: one provider per server plus auto_local, the model list shown by Avante's pickers, and the hook
-- that fills in the loaded model, address and key right before every request.
local servers = require("alexander.plugins.ai.local_ai.servers")
local hosts = require("alexander.plugins.ai.local_ai.hosts")
local models = require("alexander.plugins.ai.local_ai.models")

local M = {}

---Avante's model list for a local provider (`list_models`, called with the provider): the loaded models of the server
---that would answer. Names carry the provider, so `:AvanteModels --all` has no duplicates (auto_local + the server).
function M.models(provider)
	local id = provider and provider._name or servers.auto_id
	local server, _, place = models.resolve(id, nil, true)
	if not server then
		servers.notify(models.unavailable_message(id), vim.log.levels.WARN)
		return {}
	end
	return vim.tbl_map(function(model)
		local name = id .. "/" .. model
		return { id = model, name = name, display_name = name }
	end, models.list(place, server) or {})
end

---Provider entries for Avante's `providers` table (address, model and key are filled in before every request).
function M.providers()
	local providers = {}
	for _, id in ipairs(servers.all_ids()) do
		local server = servers.by_id[id] or servers.list[1]
		providers[id] = {
			__inherited_from = "openai",
			auth_type = "api_key", -- the `openai` entry uses the ChatGPT login
			-- A dummy key so Avante never asks for one; the host's real key (if any) is set by the hook below.
			-- (`cmd:` runs through the shell, so `echo` works on Windows too.)
			api_key_name = "cmd:echo local",
			endpoint = servers.url(hosts.this_computer, server) .. "/v1",
			model = "loaded-model", -- placeholder: the loaded model is filled in before every request
			timeout = 120000,
			-- Avante's `openai` entry now always uses the Responses API (Nov 2026; before, only for GPT-5/6 models).
			-- Local servers reliably speak only Chat Completions (/v1/chat/completions), so keep that route.
			use_response_api = false,
			support_previous_response_id = false,
			-- :AvanteModels / <leader>iam: only the models loaded right now on the server this provider would use
			-- (the inherited `openai` list is the server's plain /models, which for oMLX is every model on disk).
			-- NOTE: this CHANGES AVANTE'S DEFAULT model list for these providers (2026-12-06). To get the default
			-- back (every model the server lists), comment out this line.
			list_models = M.models,
		}
	end
	return providers
end

---Avante reads a provider's model and address as fixed text and never asks the server, so right before every request
---to a local provider (Avante's request step, `avante.libs.rig_client.start`) the server is asked which model is
---loaded, and that model, the host's address and its key are filled in. Nothing loaded / not reachable → nothing is
---sent; Avante shows the error through its normal path (as when a request can't be built).
function M.hook()
	local ok, rig = pcall(require, "avante.libs.rig_client")
	if not ok or type(rig.start) ~= "function" then
		return servers.notify(
			"Avante changed: local AI model check not installed (avante.libs.rig_client.start missing).",
			vim.log.levels.WARN
		)
	end
	local start = rig.start
	rig.start = function(provider, prompt_opts, handler_opts, ...)
		local providers = require("avante.providers")
		local id
		for _, name in ipairs(servers.all_ids()) do
			if rawget(providers, name) == provider then
				id = name
				break
			end
		end
		if not id then
			return start(provider, prompt_opts, handler_opts, ...)
		end
		local current = provider.endpoint and provider.model or nil
		local server, model, place = models.resolve(id, current, true)
		if not server then
			handler_opts.on_stop({ reason = "error", error = models.unavailable_message(id) })
			return
		end
		provider.endpoint = servers.url(place, server) .. "/v1"
		provider.model = model
		-- Avante only adds its own key reader when a provider has none; this one returns the current host's key.
		local key = hosts.key_for(place) or "local"
		provider.parse_api_key = function()
			return key
		end
		-- Don't send the ChatGPT entry's extras (reasoning_effort, 16k output limit) that local providers inherit.
		provider.extra_request_body = {}
		return start(provider, prompt_opts, handler_opts, ...)
	end
end

return M
