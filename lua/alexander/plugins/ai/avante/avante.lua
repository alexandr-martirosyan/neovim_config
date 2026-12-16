local M = {}
local local_ai = require("alexander.plugins.ai.local_ai")

M.init = function()
	local group = vim.api.nvim_create_augroup("AlexanderAvanteFileReference", { clear = true })

	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = "Avante",
		callback = function(args)
			vim.keymap.set("n", "gR", function()
				require("alexander.plugins.ai.avante.file_reference").open_under_cursor()
			end, {
				buffer = args.buf,
				desc = "Open Avante file reference",
				silent = true,
			})
		end,
	})
end

-- Avante's own ACP part (written in Rust) starts the agent program itself and finds only `<name>.exe` on Windows, but
-- npm installs `<name>.cmd` there ("program not found"). So on Windows it gets the full path, looked up when Neovim
-- starts (restart Neovim after installing a program). Elsewhere: the plain name. (2026-12-14)
function M.program(name)
	if vim.fn.has("win32") == 1 then
		local path = vim.fn.exepath(name)
		if path ~= "" then
			return path
		end
	end
	return name
end

M.opts = {
	provider = "codex",
	mode = "agentic",
	-- Preserve existing history rather than silently switching storage roots.
	history = { storage_path = vim.fn.stdpath("data") .. "/avante" },

	-- ACP providers preserved for reference
	acp_providers = {
		codex = {
			-- command = "codex-acp", -- before 2026-12-14; Windows needs the full path (M.program)
			command = M.program("codex-acp"),
			args = {
				"-c",
				'web_search="live"',
			},
			env = {
				NODE_NO_WARNINGS = "1",
			},
			auth_method = "chat-gpt",
		},
		-- Claude (Pro subscription) through Zed's ACP adapter: npm i -g @agentclientprotocol/claude-agent-acp.
		-- It uses the `claude` CLI's own login (once: `claude auth login --claudeai`); no API key.
		-- Switch with <leader>iap (a picker; `:AvanteSwitchProvider --save` keeps the choice). Permissions are asked in Avante
		-- (Avante's default ACP_PERMISSION_MODE=bypassPermissions is not read by claude-agent-acp 0.89+).
		["claude-code"] = {
			-- command = "claude-agent-acp", -- before 2026-12-14; Windows needs the full path (M.program)
			command = M.program("claude-agent-acp"),
			args = {},
			env = {
				NODE_NO_WARNINGS = "1",
			},
		},
	},

	-- Avante's own ChatGPT login (Plus/Pro subscription, no API key): `:Avante chatgpt login` once, then pick
	-- `openai` with <leader>iap; models with :AvanteModels (default gpt-6-luna). Unlike the ACP providers, Avante's
	-- own assistant does the work here. See AVANTE_BUILTIN_LOGINS.md (auto-suggestions, limits, Claude login risk).
	-- Local AI (omlx_vllm, llama_cpp, lm_studio, auto_local; see ai/local_ai.lua): pick with <leader>iap. Before every
	-- request the loaded model and the address are read from the server (M.config); nothing loaded → nothing is sent.
	providers = vim.tbl_extend("force", {
		openai = {
			auth_type = "subscription",
		},
	}, local_ai.avante_providers()),

	-- Local AI servers (none configured; uncomment one, set the model and pick it with <leader>iap).
	-- (Put an uncommented local provider inside the `providers` table above.)
	-- oMLX http://localhost:8000, llama.cpp server http://localhost:8080, LM Studio http://localhost:1234;
	-- all three offer an OpenAI-style (/v1/chat/completions) and an Anthropic-style (/v1/messages) API.
	-- providers = {
	-- 	-- OpenAI-style API
	-- 	["local-openai"] = {
	-- 		__inherited_from = "openai",
	-- 		endpoint = "http://localhost:1234/v1", -- LM Studio; oMLX :8000/v1, llama.cpp :8080/v1
	-- 		model = "model-id-from-the-server",
	-- 		api_key_name = "cmd:echo local", -- local servers need no key; a dummy stops Avante asking
	-- 		timeout = 120000,
	-- 	},
	-- 	-- Anthropic-style API (Avante adds /v1/messages)
	-- 	["local-anthropic"] = {
	-- 		__inherited_from = "claude",
	-- 		endpoint = "http://localhost:1234", -- LM Studio; oMLX :8000, llama.cpp :8080
	-- 		model = "model-id-from-the-server",
	-- 		api_key_name = "cmd:echo local",
	-- 		timeout = 120000,
	-- 	},
	-- },

	behaviour = {
		-- Avante's automatic keys use mode "v" (Visual + Select). All its keys are defined in M.keys
		-- below instead, with Visual-only ("x") where they take a selection.
		auto_set_keymaps = false,
		auto_suggestions = false,
		auto_apply_diff_after_generation = false,
		minimize_diff = true,
		auto_add_current_file = true,
		auto_approve_tool_permissions = false,
		confirmation_ui_style = "inline_buttons",
		acp_follow_agent_locations = true,
	},

	mappings = {
		ask = "<leader>iaa",
		new_ask = "<leader>ian",
		edit = "<leader>iae",
		refresh = "<leader>iar",
		focus = "<leader>iaf",
		stop = "<leader>ias",
		toggle = {
			default = "<leader>iat",
			debug = "<leader>iad",
			selection = "<leader>iaC",
			suggestion = "<leader>iaS",
			repomap = "<leader>iaR",
		},
		files = {
			add_current = "<leader>iaF",
			add_all_buffers = "<leader>iaB",
		},
		select_model = "<leader>iam",
		select_history = "<leader>iah",
		select_acp_model = "<leader>iaM",
		select_acp_mode = "<leader>iao",
		zen_mode = "<leader>iaz", -- default <leader>az made <leader>a (Harpoon add) wait for a second key
	},

	windows = {
		position = "right",
		width = 35,
		-- wrap = true, -- removed in Avante (Nov 2026): it now wraps the Avante window by itself
		ask = {
			start_insert = false,
		},
	},

	file_selector = {
		provider = "telescope",
	},

	selector = {
		provider = "telescope",
	},
}

-- NOTE: this CHANGES AVANTE'S DEFAULT BEHAVIOUR (our choice, 2026-12-06). To get Avante's default back (lists
-- remembered for the session; a fresh one only with `:AvanteModels --no-cache`), comment out the
-- `M.fresh_model_lists()` line in M.config below.
-- Avante remembers each provider's model list for the whole Neovim session, so a model loaded or unloaded meanwhile
-- (oMLX, LM Studio, a new ChatGPT model) wouldn't show up. Every model picker (<leader>iam, :AvanteModels, /models)
-- asks again instead, as `:AvanteModels --no-cache` does. Only the list is affected: requests and prompt caches aren't.
function M.fresh_model_lists()
	local ok, selector = pcall(require, "avante.model_selector")
	if not ok or type(selector.open) ~= "function" then
		return vim.notify(
			"Avante changed: model lists are no longer refreshed (avante.model_selector.open missing).",
			vim.log.levels.WARN
		)
	end
	local open = selector.open
	selector.open = function(all, timeout, _, default_query)
		return open(all, timeout, true, default_query)
	end
end

M.config = function(_, opts)
	require("avante").setup(opts)
	local_ai.hook_avante()
	M.fresh_model_lists() -- NOTE: changes Avante's default (model lists always fresh); see above to undo
end

M.cmd = {
	"Avante",
	"AvanteAsk",
	"AvanteBuild",
	"AvanteChat",
	"AvanteChatNew",
	"AvanteHistory",
	"AvanteClear",
	"AvanteEdit",
	"AvanteFocus",
	"AvanteRefresh",
	"AvanteStop",
	"AvanteSwitchProvider",
	"AvanteShowRepoMap",
	"AvanteToggle",
	"AvanteModels",
	"AvanteACPModels",
	"AvanteACPModes",
	-- Removed by Avante (Nov 2026, "drop rarely used input/selector provider switching"); set them in opts instead.
	-- "AvanteSwitchSelectorProvider",
	-- "AvanteSwitchInputProvider",
}

M.keys = {
	{ "<leader>iaa", "<cmd>AvanteAsk<CR>", mode = "n", desc = "Avante ask" },
	{ "<leader>iaa", ":AvanteAsk<CR>", mode = "x", desc = "Avante ask selection" },
	{ "<leader>iae", ":AvanteEdit<CR>", mode = "x", desc = "Avante edit selection" },
	{ "<leader>iac", "<cmd>AvanteChat<CR>", mode = "n", desc = "Avante chat" },
	-- Same action as Avante's `mappings.new_ask`, defined here so the key also loads Avante.
	{
		"<leader>ian",
		function()
			require("avante.api").ask({ new_chat = true })
		end,
		mode = { "n", "x" },
		desc = "Avante new ask",
	},
	{ "<leader>iaN", "<cmd>AvanteChatNew<CR>", mode = "n", desc = "Avante new chat" },
	{
		"<leader>iaz",
		function()
			require("avante.api").zen_mode()
		end,
		mode = "n",
		desc = "Avante zen mode",
	},
	{ "<leader>iat", "<cmd>Avante toggle<CR>", mode = "n", desc = "Toggle avante sidebar" },
	-- Previously added by Avante's automatic keymaps (behaviour.auto_set_keymaps, now off).
	{ "<leader>iad", "<Plug>(AvanteToggleDebug)", mode = "n", remap = true, desc = "Toggle avante debug" },
	{ "<leader>iaC", "<Plug>(AvanteToggleSelection)", mode = "n", remap = true, desc = "Toggle avante selection" },
	{ "<leader>iaS", "<Plug>(AvanteToggleSuggestion)", mode = "n", remap = true, desc = "Toggle avante suggestion" },
	-- `mappings.files.add_current` is only set by Avante's automatic keymaps (off), so it is defined here,
	-- doing what Avante's own mapping does: add the current buffer to the open sidebar's files. It is a
	-- toggle: a file that is already in the list (e.g. added automatically) is removed again.
	{
		"<leader>iaF",
		function()
			local sidebar = require("avante").get()
			if not (sidebar and sidebar:is_open()) then
				vim.notify("Open the Avante sidebar first to add this file", vim.log.levels.WARN, { title = "Avante" })
				return
			end
			local files = sidebar.file_selector.selected_filepaths
			local count = #files
			if not sidebar.file_selector:add_current_buffer() then
				vim.notify("This buffer is not a file", vim.log.levels.WARN, { title = "Avante" })
			elseif #files > count then
				vim.notify("Added current file to Avante", vim.log.levels.INFO, { title = "Avante" })
			else
				vim.notify("Removed current file from Avante", vim.log.levels.INFO, { title = "Avante" })
			end
		end,
		mode = "n",
		desc = "Avante add current file",
	},
	{ "<leader>iaB", "<Plug>(AvanteAddAllBuffers)", mode = "n", remap = true, desc = "Avante add all open buffers" },
	{ "<leader>iaf", "<cmd>AvanteFocus<CR>", mode = "n", desc = "Focus avante sidebar" },
	{ "<leader>iar", "<cmd>AvanteRefresh<CR>", mode = "n", desc = "Refresh avante" },
	{ "<leader>ias", "<cmd>AvanteStop<CR>", mode = "n", desc = "Stop avante request" },
	{ "<leader>iah", "<cmd>Avante resume<CR>", mode = "n", desc = "Avante history" },
	{ "<leader>iam", "<cmd>AvanteModels<CR>", mode = "n", desc = "Avante models" },
	{ "<leader>iaM", "<cmd>Avante acp models<CR>", mode = "n", desc = "Avante acp models" },
	{ "<leader>iao", "<cmd>Avante acp modes<CR>", mode = "n", desc = "Avante acp mode" },
	{ "<leader>iaR", "<cmd>AvanteShowRepoMap<CR>", mode = "n", desc = "Avante repo map" },
	{ "<leader>iap", "<cmd>AvanteSwitchProvider<CR>", mode = "n", desc = "Switch avante provider" },
}

return M
