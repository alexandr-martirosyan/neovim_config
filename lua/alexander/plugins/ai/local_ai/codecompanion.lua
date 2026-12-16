-- Local AI in CodeCompanion: an HTTP adapter per server plus auto_local (which falls back to Copilot).
local servers = require("alexander.plugins.ai.local_ai.servers")
local hosts = require("alexander.plugins.ai.local_ai.hosts")
local models = require("alexander.plugins.ai.local_ai.models")

local M = {}

---Copilot login present (CodeCompanion's Copilot adapter reads it from ~/.config/github-copilot).
function M.copilot_available()
	local dir = vim.env.CODECOMPANION_TOKEN_PATH
		or ((vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config")) .. "/github-copilot")
	return vim.fn.filereadable(dir .. "/apps.json") == 1 or vim.fn.filereadable(dir .. "/hosts.json") == 1
end

---Adapter factory for `adapters.http[id]` (its model comes from the running server). auto_local falls back to Copilot
---when no local server is reachable; with neither, CodeCompanion's request fails with its own error. Before every
---request (`handlers.setup`, run by CodeCompanion itself, before it fills in `env`) the servers are asked again: the
---current host's address and key and the model loaded right now are set; nothing loaded → setup returns false and
---nothing is sent ("Failed to setup adapter").
function M.adapter(id)
	return function()
		local adapters = require("codecompanion.adapters")
		local server, model, place = models.resolve(id)
		if not server and id == servers.auto_id and M.copilot_available() then
			return adapters.extend("copilot", {})
		end
		local target = server or servers.by_id[id] or servers.list[1]
		place = place or hosts.this_computer
		local base_setup = require("codecompanion.adapters.http.openai_compatible").handlers.setup
		local display = servers.by_id[id] and servers.by_id[id].name or "Local (auto)"
		return adapters.extend("openai_compatible", {
			name = id,
			formatted_name = server and ("%s · %s"):format(display, models.where(place, server)) or display,
			env = {
				url = servers.url(place, target) or servers.url(hosts.this_computer, target),
				api_key = "local",
			},
			schema = {
				model = {
					default = model or "local-model",
					choices = function()
						return models.list(place, target) or {}
					end,
				},
			},
			handlers = {
				setup = function(self)
					local now, loaded, at = models.resolve(id, self.parameters and self.parameters.model, true)
					if not loaded then
						return false
					end
					self.env = self.env or {}
					self.env.url = servers.url(at, now)
					self.env.api_key = hosts.key_for(at) or "local" -- servers without a key ignore it
					self.parameters = self.parameters or {}
					self.parameters.model = loaded
					if base_setup then
						return base_setup(self)
					end
					return true
				end,
			},
		})
	end
end

return M
