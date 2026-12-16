-- Local AI servers for Avante and CodeCompanion (OpenAI-style API): oMLX / vLLM, llama.cpp, LM Studio, and auto_local.
--
-- Entries are named after the server, not the model: the model is read from the running server right before every
-- request, and only a model that is loaded at that moment is ever sent (oMLX / LM Studio would load any model a request
-- names). Nothing usable → nothing is sent and the plugin shows its usual error (nothing breaks).
--
-- Files (each one job; this file is the interface the rest of the config uses):
--   servers.lua        the kinds of server (ports, ids) and their addresses; the shared message helper
--   hosts.lua          where they run: this computer + local-ai.json (git-ignored), the host choice, keys
--   models.lua         asking a server which models are loaded (the only network access), choosing server + model
--   avante.lua         Avante providers, their model lists, the request hook
--   codecompanion.lua  CodeCompanion adapters (auto_local falls back to Copilot)
--   menu.lua           :LocalAI (created in configs/mappings.lua) and its menus
-- What the rest of the config uses (ai/avante/avante.lua, ai/codecompanion/codecompanion.lua, configs/mappings.lua).
local avante = require("alexander.plugins.ai.local_ai.avante")
local codecompanion = require("alexander.plugins.ai.local_ai.codecompanion")
local menu = require("alexander.plugins.ai.local_ai.menu")

return {
	avante_providers = avante.providers,
	hook_avante = avante.hook,
	codecompanion_adapter = codecompanion.adapter,
	pick = menu.pick,
	command = menu.command,
	complete = menu.complete,
}
