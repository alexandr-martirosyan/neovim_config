-- Local AI (lua/alexander/plugins/ai/local_ai): fake servers instead of the network, temporary settings files.
local P = "alexander.plugins.ai.local_ai"
local THIS = "http://127.0.0.1"

-- What fake servers answer, by address (nil = not reachable).
local OMLX = {
	models = {
		{ id = "qwen", loaded = true, last_access = 5 },
		{ id = "draft", loaded = true, is_helper = true }, -- speculative-decoding helper
		{ id = "emb", loaded = true, engine_type = "embedding" },
		{ id = "emb2", loaded = true, engine_type = "embeddings" },
		{ id = "dec", loaded = true, engine_type = "decision" },
		{ id = "voice", loaded = true, engine_type = "audio_stt" },
		{ id = "rt", loaded = true, realtime_voice = true },
		{ id = "newest", loaded = true, last_access = 9 },
		{ id = "p1", loaded = true }, -- never used: server order
		{ id = "p2", loaded = true },
		{ id = "p3", loaded = true },
		{ id = "p4", loaded = true },
		{ id = "p5", loaded = true },
		{ id = "p6", loaded = true },
		{ id = "p7", loaded = true },
		{ id = "p8", loaded = true },
		{ id = "disk", loaded = false },
		{ loaded = true }, -- no id
	},
}
local LMSTUDIO = {
	data = {
		{ id = "a", state = "loaded", type = "llm" },
		{ id = "b", state = "not-loaded", type = "llm" },
		{ id = "rank", state = "loaded", type = "reranker" },
	},
}
local LLAMA = { data = { { id = "m1" }, { id = "m2", status = { value = "loaded" } }, { id = 3 } } }

-- Fresh local_ai modules with temporary files and fake servers; returns the parts and the list of requests.
local function setup(responses)
	T.fresh(P)
	local dir = T.tmpdir()
	local hosts = require(P .. ".hosts")
	hosts.settings_file = dir .. "/local-ai.json"
	hosts.choice_file = dir .. "/state/local-ai-host.json"
	local models = require(P .. ".models")
	local calls = {}
	models.get_json = function(url, key)
		calls[#calls + 1] = { url = url, key = key }
		local r = (responses or {})[url]
		if type(r) == "function" then
			return r()
		end
		return r
	end
	return {
		la = require(P),
		servers = require(P .. ".servers"),
		hosts = hosts,
		models = models,
		avante = require(P .. ".avante"),
		cc = require(P .. ".codecompanion"),
		menu = require(P .. ".menu"),
		calls = calls,
		dir = dir,
	}
end

local function settings(s, data)
	T.write(s.hosts.settings_file, vim.json.encode(data))
end

describe("local_ai servers", function()
	it("builds addresses for every kind of host", function()
		local s = setup()
		local omlx, llama = s.servers.by_id.omlx_vllm, s.servers.by_id.llama_cpp
		T.eq(s.servers.url({ address = "mac" }, omlx), "http://mac:8000")
		T.eq(s.servers.url({ address = "http://mac/" }, llama), "http://mac:8080")
		T.eq(s.servers.url({ address = "fe80::1" }, llama), "http://[fe80::1]:8080")
		T.eq(s.servers.url({ address = "[::1]" }, llama), "http://[::1]:8080")
		T.eq(s.servers.url({ address = "a:b" }, llama), "http://a:b:8080") -- one colon: not an IPv6 address
		T.eq(s.servers.url({ url = "https://t.example/x//", tool = "llama_cpp" }, llama), "https://t.example/x")
		T.eq(s.servers.url({ url = "https://t.example", tool = "llama_cpp" }, omlx), nil)
		T.eq(s.servers.url({ urls = { llama_cpp = "http://l:1/" } }, llama), "http://l:1")
		T.eq(s.servers.url({ urls = { llama_cpp = "http://l:1" } }, omlx), nil)
		T.eq(s.servers.url({ urls = { llama_cpp = 5 } }, llama), nil)
	end)

	it("knows which addresses are this computer", function()
		local s = setup()
		T.ok(s.servers.on_this_computer("http://127.0.0.1:8000"))
		T.ok(s.servers.on_this_computer("http://localhost:1234/v1"))
		T.ok(s.servers.on_this_computer("http://[::1]:8080"))
		T.ok(not s.servers.on_this_computer("http://mac:8000"))
		T.ok(not s.servers.on_this_computer("http://localhostx:8000"))
	end)

	it("lists ids and recognises its own entries", function()
		local s = setup()
		T.eq(s.servers.all_ids(), { "auto_local", "omlx_vllm", "llama_cpp", "lm_studio" })
		T.ok(s.servers.is_local("auto_local") and s.servers.is_local("lm_studio"))
		T.ok(not s.servers.is_local("openai") and not s.servers.is_local(nil))
	end)

	it("titles its messages", function()
		local s = setup()
		local seen
		T.stub(vim, "notify", function(msg, level, opts)
			seen = { msg, level, opts.title }
		end)
		s.servers.notify("hi")
		T.eq(seen, { "hi", vim.log.levels.INFO, "Local AI" })
		s.servers.notify("w", vim.log.levels.WARN)
		T.eq(seen[2], vim.log.levels.WARN)
	end)
end)

describe("local_ai hosts", function()
	it("uses this computer only without a settings file", function()
		local s = setup()
		T.eq(s.hosts.list(), {})
		T.eq(s.hosts.mode(), "auto")
		T.eq(s.hosts.places(), { s.hosts.this_computer })
		T.eq(s.hosts.find("local"), s.hosts.this_computer)
		T.eq(s.hosts.find("nope"), nil)
	end)

	it("reads valid hosts and skips (and reports) invalid ones", function()
		local s = setup()
		local notes = T.notifications()
		settings(s, {
			hosts = {
				{ name = "mac", address = "mac.lan" },
				{ name = "tunnel", url = "https://x", tool = "lm_studio" },
				{ name = "lab", urls = { llama_cpp = "http://lab:1" } },
				{ name = "badlink", url = "https://y" }, -- link without tool
				{ name = "local", address = "x" }, -- reserved
				{ name = "auto", address = "x" }, -- reserved
				{ name = "bad name", address = "x" },
				{ name = "noaddr" },
				"text",
				5,
			},
		})
		T.eq(
			vim.tbl_map(function(h)
				return h.name
			end, s.hosts.list()),
			{ "mac", "tunnel", "lab" }
		)
		T.eq(#notes, 1)
		T.eq(
			notes[1].msg,
			"local-ai.json: skipped host(s) badlink, local, auto, bad name, noaddr, 9, 10 (see local-ai.example.json)."
		)
		s.hosts.list() -- unchanged file: not read again, no second message
		T.eq(#notes, 1)
		T.eq(#s.hosts.places(), 4)
	end)

	it("warns about a file that isn't JSON and notices when it changes", function()
		local s = setup()
		local notes = T.notifications()
		T.write(s.hosts.settings_file, "{ not json")
		T.eq(s.hosts.list(), {})
		T.has(notes[1].msg, "isn't valid JSON")
		T.write(s.hosts.settings_file, '{"hosts":[{"name":"mac","address":"m"}],"x":1}')
		T.eq(#s.hosts.list(), 1)
		T.write(s.hosts.settings_file, '{"hosts":"wrong"}')
		T.eq(s.hosts.list(), {})
	end)

	it("remembers the host choice on this machine and falls back to auto", function()
		local s = setup()
		settings(s, { hosts = { { name = "mac", address = "m" } } })
		local gen = s.hosts.generation
		s.hosts.save_mode("mac")
		T.ok(s.hosts.generation > gen)
		T.eq(s.hosts.mode(), "mac")
		T.eq(s.hosts.places(), { s.hosts.find("mac") })
		T.eq(vim.json.decode(T.read(s.hosts.choice_file)), { host = "mac" })
		-- a fresh start reads the choice back
		local file, choice = s.hosts.settings_file, s.hosts.choice_file
		T.fresh(P)
		local hosts = require(P .. ".hosts")
		hosts.settings_file, hosts.choice_file = file, choice
		T.eq(hosts.mode(), "mac")
		settings({ hosts = hosts }, { hosts = {} }) -- host removed → auto
		T.eq(hosts.mode(), "auto")
		hosts.save_mode("local")
		T.eq(hosts.places(), { hosts.this_computer })
	end)

	it("still works when the choice can't be saved", function()
		local s = setup()
		s.hosts.choice_file = s.dir -- a folder: the file can't be written
		s.hosts.save_mode("local")
		T.eq(s.hosts.mode(), "local")
		-- the state folder can't be created (a file is in the way)
		T.write(s.dir .. "/blocker", "x")
		s.hosts.choice_file = s.dir .. "/blocker/state/choice.json"
		s.hosts.save_mode("auto")
		T.eq(s.hosts.mode(), "auto")
		s.hosts.save_mode("local")
		T.eq(s.hosts.mode(), "local")
	end)

	it("picks the key: this session, then the file, then the environment variable", function()
		local s = setup()
		T.env("LOCAL_AI_TEST_KEY", "from-env")
		local h = { name = "mac", api_key_env = "LOCAL_AI_TEST_KEY" }
		T.eq(s.hosts.key_for(h), "from-env")
		h.api_key = "from-file"
		T.eq(s.hosts.key_for(h), "from-file")
		s.hosts.set_session_key("mac", "typed")
		T.eq(s.hosts.key_for(h), "typed")
		T.eq(s.hosts.key_for({ name = "x", api_key = "" }), nil)
		T.eq(s.hosts.key_for({ name = "y", api_key_env = "LOCAL_AI_TEST_UNSET_VAR" }), nil)
	end)

	it("adds, replaces and removes hosts in the file (only you can read it)", function()
		local s = setup()
		local notes = T.notifications()
		settings(s, { note = "kept", hosts = { { name = "mac", address = "old", api_key = "sk", api_key_env = "K" } } })
		s.hosts.add("mac", "new.lan")
		s.hosts.add("tun", "https://t.example", "lm_studio")
		local data = vim.json.decode(T.read(s.hosts.settings_file))
		T.eq(data.note, "kept")
		T.eq(data.hosts, {
			{ name = "mac", address = "new.lan", api_key = "sk", api_key_env = "K" },
			{ name = "tun", url = "https://t.example", tool = "lm_studio" },
		})
		T.eq(notes[1].msg, "Local AI host mac updated: new.lan.")
		T.eq(notes[2].msg, "Local AI host tun added: https://t.example.")
		local _, count = T.read(s.hosts.settings_file):gsub('"hosts"', "")
		T.eq(count, 1)
		if vim.fn.has("win32") == 0 then
			T.eq(vim.uv.fs_stat(s.hosts.settings_file).mode % 512, 384) -- 0600
		end
		-- one host per line
		T.has(T.read(s.hosts.settings_file), '\n    {"', true)
		s.hosts.remove("mac")
		T.eq(#vim.json.decode(T.read(s.hosts.settings_file)).hosts, 1)
		T.eq(notes[#notes].msg, "Local AI host mac removed.")
		s.hosts.remove("ghost")
		T.eq(notes[#notes].msg, "No host named ghost.")
		-- Windows has no Unix permissions: no chmod there
		local chmod = 0
		T.stub(vim.uv, "fs_chmod", function()
			chmod = chmod + 1
		end)
		local win = 1
		T.stub(vim.fn, "has", function(feature)
			return feature == "win32" and win or 0
		end)
		s.hosts.add("w", "w.lan")
		T.eq(chmod, 0)
		win = 0
		s.hosts.add("u", "u.lan")
		T.eq(chmod, 1)
	end)

	it("refuses hosts it couldn't use", function()
		local s = setup()
		local notes = T.notifications()
		s.hosts.add("x", "https://link-without-tool")
		s.hosts.add("auto", "1.2.3.4")
		T.eq(#notes, 2)
		T.eq(
			notes[1].msg,
			"Can't add that host: use a simple name (not local/auto) and, for a link, a tool: omlx_vllm, llama_cpp or lm_studio."
		)
		T.eq(vim.uv.fs_stat(s.hosts.settings_file), nil)
	end)

	it("opens the settings file, creating it when missing", function()
		local s = setup()
		s.hosts.edit()
		T.same_file(vim.api.nvim_buf_get_name(0), s.hosts.settings_file)
		T.eq(vim.json.decode(T.read(s.hosts.settings_file)), { hosts = {} })
		s.hosts.edit() -- exists now: just opens it
		vim.cmd("silent! %bwipeout!")
	end)
end)

describe("local_ai models", function()
	it("asks curl with a short limit and passes the key on stdin", function()
		local s = setup()
		s.models.get_json = nil -- use the real function (module field restored by fresh modules later)
		T.fresh(P)
		local models = require(P .. ".models")
		local seen = {}
		T.stub(vim, "system", function(args, opts)
			seen[#seen + 1] = { args = args, stdin = opts.stdin, opts = opts }
			return {
				wait = function()
					return { code = 0, stdout = '{"data":[]}' }
				end,
			}
		end)
		T.eq(models.get_json("http://127.0.0.1:8000/v1/models"), { data = {} })
		T.eq(seen[1].args, { "curl", "-s", "--max-time", "1", "http://127.0.0.1:8000/v1/models" })
		T.eq(seen[1].stdin, nil)
		T.eq(seen[1].opts.text, true)
		models.get_json("http://mac:8000/v1/models", "sk-1")
		T.eq(seen[2].args, { "curl", "-s", "--max-time", "3", "http://mac:8000/v1/models", "-H", "@-" })
		T.eq(seen[2].stdin, "Authorization: Bearer sk-1")
	end)

	it("returns nothing for errors, empty answers, non-JSON and JSON that isn't an object", function()
		T.fresh(P)
		local models = require(P .. ".models")
		local answer
		T.stub(vim, "system", function()
			if answer == "throw" then
				error("no curl")
			end
			return {
				wait = function()
					return answer
				end,
			}
		end)
		for _, a in ipairs({
			"throw",
			{ code = 7, stdout = "" },
			{ code = 7, stdout = '{"error":"partial answer"}' },
			{ code = 0, stdout = "" },
			{ code = 0 },
			{ code = 0, stdout = "<html>" },
			{ code = 0, stdout = "42" },
		}) do
			answer = a
			T.eq(models.get_json("http://127.0.0.1:1/x"), nil, vim.inspect(a))
		end
	end)

	it("lists only loaded chat models of oMLX, newest first", function()
		local s = setup({ [THIS .. ":8000/v1/models/status"] = OMLX })
		T.eq(
			s.models.list(s.hosts.this_computer, s.servers.by_id.omlx_vllm),
			{ "newest", "qwen", "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8" }
		)
	end)

	it("lists only loaded chat models of LM Studio", function()
		local s = setup({ [THIS .. ":1234/api/v0/models"] = LMSTUDIO })
		T.eq(s.models.list(s.hosts.this_computer, s.servers.by_id.lm_studio), { "a" })
	end)

	it("lists llama.cpp models with the loaded ones first", function()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA })
		T.eq(s.models.list(s.hosts.this_computer, s.servers.by_id.llama_cpp), { "m2", "m1" })
	end)

	it("falls back to the plain model list for vLLM on oMLX's port", function()
		local s = setup({ [THIS .. ":8000/v1/models"] = { data = { { id = "v" } } } })
		T.eq(s.models.list(s.hosts.this_computer, s.servers.by_id.omlx_vllm), { "v" })
		T.eq(#s.calls, 2) -- status endpoint first, then /v1/models
	end)

	it("treats an answer without a model list as not reachable", function()
		local s = setup({
			[THIS .. ":8000/v1/models/status"] = { error = "x" },
			[THIS .. ":8000/v1/models"] = { object = "list" },
		})
		T.eq(s.models.list(s.hosts.this_computer, s.servers.by_id.omlx_vllm), nil)
		T.eq(s.models.list({ name = "t", url = "https://x", tool = "lm_studio" }, s.servers.by_id.llama_cpp), nil)
	end)

	it("remembers answers for a few seconds; fresh, forget and host changes ask again", function()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA })
		local here, llama = s.hosts.this_computer, s.servers.by_id.llama_cpp
		s.models.list(here, llama)
		s.models.list(here, llama)
		T.eq(#s.calls, 1)
		s.models.list(here, llama, true)
		T.eq(#s.calls, 2)
		s.models.forget()
		s.models.list(here, llama)
		T.eq(#s.calls, 3)
		s.hosts.set_session_key("local", "k") -- a new key: ask again, with the key
		s.models.list(here, llama)
		T.eq(#s.calls, 4)
		T.eq(s.calls[4].key, "k")
		local now = os.time()
		local offset = 0
		T.stub(os, "time", function()
			return now + offset
		end)
		s.models.forget()
		s.models.list(here, llama)
		T.eq(#s.calls, 5)
		offset = 5 -- still remembered at exactly 5 seconds
		s.models.list(here, llama)
		T.eq(#s.calls, 5)
		offset = 6
		s.models.list(here, llama)
		T.eq(#s.calls, 6)
	end)

	it("resolves auto_local to the first server with a loaded model", function()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA, [THIS .. ":1234/api/v0/models"] = LMSTUDIO })
		local server, model, place = s.models.resolve("auto_local")
		T.eq({ server.id, model, place.name }, { "llama_cpp", "m2", "local" })
		-- a server id resolves to itself; an unknown id to the first server
		server, model = s.models.resolve("lm_studio")
		T.eq({ server.id, model }, { "lm_studio", "a" })
		T.eq(s.models.resolve("unknown"), nil)
		-- keeps the current model while it is loaded, else the one chosen in :LocalAI
		T.eq(select(2, s.models.resolve("llama_cpp", "m1")), "m1")
		s.models.pin("llama_cpp", "m1")
		T.eq(select(2, s.models.resolve("llama_cpp", "gone")), "m1")
		T.eq(s.models.pinned(), "llama_cpp")
		T.eq(s.models.chosen("llama_cpp"), "m1")
		-- pinned: auto_local uses only that server
		s.models.pin("lm_studio", "a")
		T.eq(s.models.resolve("auto_local").id, "lm_studio")
		s.models.pin(nil)
		T.eq(s.models.pinned(), nil)
		T.eq(s.models.chosen("lm_studio"), "a")
	end)

	it("skips servers with nothing loaded and tries the listed hosts after this computer", function()
		local s = setup({
			[THIS .. ":8000/v1/models/status"] = { models = {} }, -- running, nothing loaded
			["http://mac:8080/v1/models"] = { data = { { id = "remote" } } },
		})
		settings(s, { hosts = { { name = "mac", address = "mac", api_key = "sk" } } })
		local server, model, place = s.models.resolve("auto_local")
		T.eq({ server.id, model, place.name }, { "llama_cpp", "remote", "mac" })
		T.eq(s.calls[#s.calls].key, "sk")
		T.eq(s.models.resolve("lm_studio"), nil)
	end)

	it("describes where a server is", function()
		local s = setup()
		T.eq(s.models.where(s.hosts.this_computer, s.servers.by_id.llama_cpp), "llama.cpp (:8080)")
		T.eq(s.models.where({ name = "mac", address = "mac" }, s.servers.by_id.lm_studio), "LM Studio on mac (mac:1234)")
		T.eq(
			s.models.where({ name = "t", url = "https://t.example", tool = "lm_studio" }, s.servers.by_id.llama_cpp),
			"llama.cpp on t (?)"
		)
		T.eq(
			s.models.where({ name = "local", urls = { llama_cpp = "https://x" } }, s.servers.by_id.llama_cpp),
			"llama.cpp on local (x)"
		)
	end)

	it("explains why nothing can be used", function()
		local s = setup({ [THIS .. ":1234/api/v0/models"] = { data = {} } })
		T.eq(
			s.models.unavailable_message("lm_studio"),
			"LM Studio (:1234) is running but has no model loaded; load one there first."
		)
		T.eq(
			s.models.unavailable_message("auto_local"),
			"No local AI is reachable (checked oMLX / vLLM (:8000), llama.cpp (:8080), LM Studio (:1234))."
		)
	end)
end)

describe("local_ai in Avante", function()
	-- A fake Avante request step and provider table.
	local function fake_avante()
		local started = {}
		local rig = {
			start = function(provider, prompt, handler, extra)
				started[#started + 1] = { provider = provider, prompt = prompt, extra = extra }
				return "sent"
			end,
		}
		local providers = {}
		T.stub(package.loaded, "avante.libs.rig_client", rig)
		T.stub(package.loaded, "avante.providers", providers)
		return rig, providers, started
	end

	it("adds one provider per server plus auto_local", function()
		local s = setup()
		local providers = s.avante.providers()
		T.eq(vim.tbl_keys(providers), vim.tbl_keys({ auto_local = 1, omlx_vllm = 1, llama_cpp = 1, lm_studio = 1 }))
		local p = providers.lm_studio
		T.eq(p.__inherited_from, "openai")
		T.eq(p.endpoint, "http://127.0.0.1:1234/v1")
		T.eq(providers.auto_local.endpoint, "http://127.0.0.1:8000/v1")
		T.eq({ p.api_key_name, p.auth_type, p.model }, { "cmd:echo local", "api_key", "loaded-model" })
		T.eq({ p.use_response_api, p.support_previous_response_id, p.timeout }, { false, false, 120000 })
		T.eq(p.list_models, s.avante.models)
	end)

	it("shows only the loaded models in Avante's model picker", function()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA })
		T.eq(s.avante.models({ _name = "llama_cpp" }), {
			{ id = "m2", name = "llama_cpp/m2", display_name = "llama_cpp/m2" },
			{ id = "m1", name = "llama_cpp/m1", display_name = "llama_cpp/m1" },
		})
		T.eq(s.avante.models(nil)[1].name, "auto_local/m2")
		local notes = T.notifications()
		T.eq(s.avante.models({ _name = "lm_studio" }), {})
		T.has(notes[1].msg, "No local AI is reachable")
	end)

	it("asks the server again for every model list and every request (no remembered answers)", function()
		local responses = { [THIS .. ":8080/v1/models"] = LLAMA }
		local s = setup(responses)
		T.eq(s.avante.models({ _name = "llama_cpp" })[1].id, "m2")
		responses[THIS .. ":8080/v1/models"] = { data = { { id = "new" } } } -- loaded a moment later
		T.eq(s.avante.models({ _name = "llama_cpp" })[1].id, "new")
		local rig, providers = fake_avante()
		s.avante.hook()
		local p = {}
		providers.llama_cpp = p
		responses[THIS .. ":8080/v1/models"] = { data = { { id = "newer" } } }
		rig.start(p, "q", {})
		T.eq(p.model, "newer")
	end)

	it("fills in the loaded model, address and key before every request", function()
		local s = setup({ ["http://mac:8080/v1/models"] = LLAMA })
		settings(s, { hosts = { { name = "mac", address = "mac", api_key = "sk-mac" } } })
		local rig, providers, started = fake_avante()
		s.avante.hook()
		local p = { endpoint = "x", model = "loaded-model", extra_request_body = { reasoning_effort = "high" } }
		providers.auto_local = p
		T.eq(rig.start(p, "prompt", {}, "more"), "sent")
		T.eq(started[1].prompt, "prompt")
		T.eq(started[1].extra, "more")
		T.eq({ p.endpoint, p.model, p.parse_api_key() }, { "http://mac:8080/v1", "m2", "sk-mac" })
		T.eq(p.extra_request_body, {})
		-- keeps the model the provider already uses while it is loaded
		p.model = "m1"
		rig.start(p, "again", {})
		T.eq(p.model, "m1")
	end)

	it("sends a dummy key to servers without one", function()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA })
		local rig, providers = fake_avante()
		s.avante.hook()
		local p = {}
		providers.llama_cpp = p
		rig.start(p, "q", {})
		T.eq({ p.model, p.parse_api_key() }, { "m2", "local" })
	end)

	it("sends nothing and reports the reason when no model is loaded", function()
		local s = setup()
		local rig, providers, started = fake_avante()
		s.avante.hook()
		local p = {}
		providers.lm_studio = p
		local stopped
		rig.start(p, "q", {
			on_stop = function(r)
				stopped = r
			end,
		})
		T.eq(#started, 0)
		T.eq(stopped.reason, "error")
		T.has(stopped.error, "No local AI is reachable")
	end)

	it("leaves other providers alone", function()
		local s = setup()
		local rig, providers, started = fake_avante()
		s.avante.hook()
		local openai = { model = "gpt" }
		providers.openai = openai
		rig.start(openai, "q", {})
		T.eq(started[1].provider, openai)
		T.eq(openai.model, "gpt")
		T.eq(#s.calls, 0)
	end)

	it("warns (and changes nothing) when Avante's request step has moved", function()
		local s = setup()
		local notes = T.notifications()
		T.stub(package.loaded, "avante.libs.rig_client", { start = "not a function" })
		s.avante.hook()
		T.eq(notes[1].msg, "Avante changed: local AI model check not installed (avante.libs.rig_client.start missing).")
	end)

	it("hooks into the real Avante request step", function()
		local ok, rig = pcall(require, "avante.libs.rig_client")
		if not ok then
			T.skip("avante.nvim not installed")
		end
		T.ok(type(rig.start) == "function", "avante.libs.rig_client.start is gone: update local_ai/avante.lua")
	end)
end)

describe("local_ai in CodeCompanion", function()
	it("finds a Copilot login", function()
		local s = setup()
		local dir = T.tmpdir()
		T.env("CODECOMPANION_TOKEN_PATH", dir)
		T.ok(not s.cc.copilot_available())
		T.write(dir .. "/hosts.json", "{}")
		T.ok(s.cc.copilot_available())
		T.env("CODECOMPANION_TOKEN_PATH", nil)
		T.env("XDG_CONFIG_HOME", T.tmpdir())
		T.ok(not s.cc.copilot_available())
		T.write(vim.env.XDG_CONFIG_HOME .. "/github-copilot/apps.json", "{}")
		T.ok(s.cc.copilot_available())
		-- no XDG_CONFIG_HOME: ~/.config
		T.env("XDG_CONFIG_HOME", nil)
		T.env("HOME", T.tmpdir())
		T.ok(not s.cc.copilot_available())
		T.write(vim.env.HOME .. "/.config/github-copilot/hosts.json", "{}")
		T.ok(s.cc.copilot_available())
	end)

	local function need_codecompanion()
		if not pcall(require, "codecompanion.adapters") then
			T.skip("codecompanion.nvim not installed")
		end
	end

	it("builds an adapter for the loaded model and refreshes it before every request", function()
		need_codecompanion()
		local responses = { [THIS .. ":8080/v1/models"] = LLAMA }
		local s = setup(responses)
		local a = s.cc.adapter("llama_cpp")()
		T.eq(a.name, "llama_cpp")
		T.eq(a.formatted_name, "llama.cpp · llama.cpp (:8080)")
		T.eq(a.env.url, "http://127.0.0.1:8080")
		T.eq(a.schema.model.default, "m2")
		T.eq(a.schema.model.choices(), { "m2", "m1" })
		T.eq(a.env.api_key, "local") -- local servers need no key; this one stops CodeCompanion asking
		-- before a request: the model loaded now, the host's key
		responses[THIS .. ":8080/v1/models"] = { data = { { id = "m9" } } }
		a.parameters = { model = "m2" }
		T.ok(a.handlers.setup(a) ~= false)
		T.eq({ a.env.url, a.env.api_key, a.parameters.model }, { "http://127.0.0.1:8080", "local", "m9" })
		-- nothing loaded: no request
		responses[THIS .. ":8080/v1/models"] = nil
		T.eq(a.handlers.setup(a), false)
	end)

	it("falls back to Copilot for auto_local, else names the server it waits for", function()
		need_codecompanion()
		local s = setup()
		T.stub(s.cc, "copilot_available", function()
			return true
		end)
		T.eq(s.cc.adapter("auto_local")().name, "copilot")
		s.cc.copilot_available = function()
			return false
		end
		local a = s.cc.adapter("auto_local")()
		T.eq({ a.name, a.formatted_name, a.env.url }, { "auto_local", "Local (auto)", "http://127.0.0.1:8000" })
		T.eq(a.schema.model.default, "local-model")
		T.eq(a.schema.model.choices(), {})
		local b = s.cc.adapter("lm_studio")()
		T.eq({ b.formatted_name, b.env.url }, { "LM Studio", "http://127.0.0.1:1234" })
	end)

	it("works when CodeCompanion's base setup is missing", function()
		need_codecompanion()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA })
		local base = require("codecompanion.adapters.http.openai_compatible").handlers
		T.stub(base, "setup", nil)
		local a = s.cc.adapter("llama_cpp")()
		a.parameters, a.env = nil, nil
		T.eq(a.handlers.setup(a), true)
		T.eq(a.parameters.model, "m2")
	end)

	it("hands the request to CodeCompanion's own setup and uses the host that answers", function()
		need_codecompanion()
		local s = setup({ ["http://mac:8080/v1/models"] = LLAMA })
		settings(s, { hosts = { { name = "mac", address = "mac" } } })
		local base = require("codecompanion.adapters.http.openai_compatible").handlers
		T.stub(base, "setup", function()
			return "base-result"
		end)
		local a = s.cc.adapter("llama_cpp")()
		T.eq(a.env.url, "http://mac:8080")
		T.eq(a.formatted_name, "llama.cpp · llama.cpp on mac (mac:8080)")
		T.eq(a.handlers.setup(a), "base-result")
	end)
end)

describe("local_ai :LocalAI", function()
	it("pins the server auto_local uses (one model, several models, back to auto)", function()
		local s = setup({ [THIS .. ":8080/v1/models"] = LLAMA, [THIS .. ":1234/api/v0/models"] = LMSTUDIO })
		local notes = T.notifications()
		local prompts = T.answers({
			function(items)
				return items[4] -- LM Studio: one model, no second menu
			end,
		})
		s.menu.pick()
		T.eq(
			vim.tbl_map(function(i)
				return i.label
			end, prompts[1].items),
			{
				"Auto: first running tool  (current)",
				"oMLX / vLLM  ✗ not reachable",
				"llama.cpp (:8080)  ✓ m2 (+1 more)",
				"LM Studio (:1234)  ✓ a",
			}
		)
		T.eq(prompts[1].opts.format_item(prompts[1].items[2]), "oMLX / vLLM  ✗ not reachable")
		T.has(prompts[1].prompt, "host: auto")
		T.eq({ s.models.pinned(), s.models.chosen("lm_studio") }, { "lm_studio", "a" })
		T.has(notes[#notes].msg, "LM Studio (:1234), model a")
		-- llama.cpp has two models: a second menu asks which
		prompts = T.answers({
			function(items)
				return items[3]
			end,
			"m1",
		})
		s.menu.pick()
		T.eq(prompts[1].items[4].label, "LM Studio (:1234)  ✓ a  (current)")
		T.eq(prompts[2].items, { "m2", "m1" })
		T.eq({ s.models.pinned(), s.models.chosen("llama_cpp") }, { "llama_cpp", "m1" })
		T.answers({
			function(items)
				return items[1]
			end,
		})
		s.menu.pick()
		T.eq(s.models.pinned(), nil)
		T.has(notes[#notes].msg, "automatic")
	end)

	it("shows the first host that has a model loaded", function()
		local s = setup({
			[THIS .. ":1234/api/v0/models"] = { data = {} }, -- this computer: LM Studio idle
			["http://mac:1234/api/v0/models"] = LMSTUDIO,
		})
		settings(s, { hosts = { { name = "mac", address = "mac" } } })
		local prompts = T.answers({ nil })
		s.menu.pick()
		T.eq(prompts[1].items[4].label, "LM Studio on mac (mac:1234)  ✓ a")
	end)

	it("keeps the choice when the picked server can't be used, or nothing is picked", function()
		local s = setup({ [THIS .. ":1234/api/v0/models"] = { data = {} } })
		local notes = T.notifications()
		T.answers({
			function(items)
				T.eq(items[4].label, "LM Studio (:1234)  ✗ no model loaded")
				return items[4]
			end,
		})
		s.menu.pick()
		T.has(notes[1].msg, "Keeping the current choice")
		T.eq(s.models.pinned(), nil)
		T.answers({ nil })
		s.menu.pick()
		-- several models, but the second menu is cancelled
		local s2 = setup({ [THIS .. ":8080/v1/models"] = LLAMA })
		T.answers({
			function(items)
				return items[3]
			end,
			nil,
		})
		s2.menu.pick()
		T.eq(s2.models.pinned(), nil)
	end)

	it("shows what is reachable on every host", function()
		local s = setup({
			[THIS .. ":8080/v1/models"] = LLAMA,
			[THIS .. ":1234/api/v0/models"] = { data = {} },
		})
		settings(s, { hosts = { { name = "mac", address = "mac", api_key = "k" } } })
		local text = s.menu.status()
		T.eq(vim.split(text, "\n"), {
			"Local AI host: auto (this computer, then the listed hosts)",
			"this computer",
			"  oMLX / vLLM (:8000) — not reachable",
			"  llama.cpp (:8080) — ✓ m2",
			"  LM Studio (:1234) — no model loaded",
			"mac",
			"  oMLX / vLLM on mac (mac:8000) — not reachable",
			"  llama.cpp on mac (mac:8080) — not reachable",
			"  LM Studio on mac (mac:1234) — not reachable",
			"  (API key set)",
		})
		-- asks again every time (a model loaded a moment ago shows up)
		s.models.list(s.hosts.this_computer, s.servers.by_id.llama_cpp)
		local llama_url = THIS .. ":8080/v1/models"
		local calls = #s.calls
		s.menu.status()
		T.ok(#vim.tbl_filter(function(c)
			return c.url == llama_url
		end, vim.list_slice(s.calls, calls + 1)) == 1, "status asked llama.cpp again")
		s.hosts.save_mode("mac")
		T.has(s.menu.status(), "this computer  (not used now)")
		T.has(s.menu.status(), "Local AI host: mac")
	end)

	it("picks, adds and edits hosts from the menu", function()
		local s = setup()
		local notes = T.notifications()
		settings(s, { hosts = { { name = "lab", urls = { llama_cpp = "http://lab:1" } } } })
		local prompts = T.answers({
			function(items)
				return items[3]
			end,
		})
		s.menu.host_picker()
		T.eq(prompts[1].items[3].label, "lab  (llama_cpp)")
		T.eq(
			vim.tbl_map(function(i)
				return i.label
			end, prompts[1].items),
			{
				"Auto: this computer, then each listed host",
				"This computer",
				"lab  (llama_cpp)",
				"Add a host…",
				"Edit local-ai.json",
			}
		)
		T.eq(prompts[1].opts.format_item(prompts[1].items[1]), "Auto: this computer, then each listed host  (current)")
		T.eq(s.hosts.mode(), "lab")
		T.has(notes[#notes].msg, "Local AI host: lab")
		-- add by address
		T.answers({
			function(items)
				return items[#items - 1]
			end,
			"mac",
			"mac.lan",
		})
		s.menu.host_picker()
		T.eq(s.hosts.find("mac").address, "mac.lan")
		-- add by link: then which server is behind it
		prompts = T.answers({
			function(items)
				return items[#items - 1]
			end,
			"tun",
			"https://t.example",
			function(servers)
				return servers[3]
			end,
		})
		s.menu.host_picker()
		T.eq(prompts[4].opts.format_item(prompts[4].items[1]), "oMLX / vLLM")
		T.eq(s.hosts.find("tun").tool, "lm_studio")
		-- picking "This computer"
		T.answers({
			function(items)
				return items[2]
			end,
		})
		s.menu.host_picker()
		T.eq(s.hosts.mode(), "local")
		-- cancelled at each step: nothing changes (an empty name stops at once)
		for _, answers in ipairs({
			{ nil },
			{
				function(items)
					return items[#items - 1]
				end,
				"",
				"never asked",
			},
			{
				function(items)
					return items[#items - 1]
				end,
				"x",
				nil,
			},
			{
				function(items)
					return items[#items - 1]
				end,
				"y",
				"https://y",
				nil,
			},
		}) do
			local asked = T.answers(answers)
			s.menu.host_picker()
			if answers[2] == "" then
				T.eq(#asked, 2, "no address asked after an empty name")
			end
		end
		T.eq(#s.hosts.list(), 3)
		-- the labels show each host's address, link or servers
		settings(s, {
			hosts = {
				{ name = "mac", address = "mac.lan" },
				{ name = "tun", url = "https://t", tool = "lm_studio" },
				{ name = "lab", urls = { llama_cpp = "http://a", lm_studio = "http://b" } },
			},
		})
		prompts = T.answers({ nil })
		s.menu.host_picker()
		T.eq(prompts[1].items[3].label, "mac  (mac.lan)")
		T.eq(prompts[1].items[4].label, "tun  (https://t)")
		T.has(prompts[1].items[5].label, "lab  (l")
		T.has(prompts[1].items[5].label, ", ")
		-- edit
		T.answers({
			function(items)
				return items[#items]
			end,
		})
		s.menu.host_picker()
		T.same_file(vim.api.nvim_buf_get_name(0), s.hosts.settings_file)
		vim.cmd("silent! %bwipeout!")
	end)

	it("takes a key for this session only", function()
		local s = setup()
		local notes = T.notifications()
		settings(s, { hosts = { { name = "mac", address = "mac" } } })
		local typed = { "secret", "", "other" }
		T.stub(vim.fn, "inputsecret", function()
			return table.remove(typed, 1)
		end)
		s.menu.set_key("mac")
		T.eq(s.hosts.key_for(s.hosts.find("mac")), "secret")
		T.has(notes[1].msg, "Key set for mac")
		s.menu.set_key("mac") -- empty: nothing changes
		T.eq(#notes, 1)
		local prompts = T.answers({ "local" })
		s.menu.set_key()
		T.eq(prompts[1].items, { "local", "mac" })
		T.eq(s.hosts.key_for(s.hosts.this_computer), "other")
		T.answers({ nil })
		s.menu.set_key()
		T.eq(T.read(s.hosts.settings_file):find("secret"), nil) -- never written to the file
	end)

	it("runs every :LocalAI form", function()
		local s = setup()
		local notes = T.notifications()
		local called = {}
		for _, name in ipairs({ "pick", "host_picker", "set_key" }) do
			T.stub(s.menu, name, function(arg)
				called[#called + 1] = name .. ":" .. tostring(arg)
			end)
		end
		s.menu.command({})
		s.menu.command({ "host" })
		s.menu.command({ "key" })
		s.menu.command({ "key", "mac" })
		T.eq(called, { "pick:nil", "host_picker:nil", "set_key:nil", "set_key:mac" })
		s.menu.command({ "host", "add", "mac", "mac.lan" })
		T.eq(s.hosts.find("mac").address, "mac.lan")
		s.menu.command({ "host", "add", "t", "https://t", "llama_cpp" })
		T.eq(s.hosts.find("t").tool, "llama_cpp")
		local before = #notes
		s.menu.command({ "host", "mac" })
		T.eq(s.hosts.mode(), "mac")
		T.eq(#notes, before + 1)
		T.has(notes[#notes].msg, "Local AI host: mac")
		s.menu.command({ "host", "auto" })
		T.eq(s.hosts.mode(), "auto")
		s.menu.command({ "host", "remove", "t" })
		T.eq(s.hosts.find("t"), nil)
		s.menu.command({ "status" })
		T.has(notes[#notes].msg, "Local AI host: auto")
		local n = #notes
		s.menu.command({ "host", "ghost" })
		T.has(notes[n + 1].msg, "Unknown host ghost")
		s.menu.command({ "host", "add", "only-name" })
		T.eq(notes[#notes].msg:sub(1, 17), "Unknown host add.")
		T.ok(s.hosts.find("mac"), "nothing removed")
		s.menu.command({ "bogus" })
		T.has(notes[#notes].msg, ":LocalAI | :LocalAI host")
		T.eq(notes[#notes].level, vim.log.levels.WARN)
		s.menu.command({ "host", "edit" })
		T.same_file(vim.api.nvim_buf_get_name(0), s.hosts.settings_file)
		vim.cmd("silent! %bwipeout!")
	end)

	it("completes every :LocalAI argument", function()
		local s = setup()
		settings(s, { hosts = { { name = "mac", address = "m" } } })
		T.eq(s.menu.complete("", "LocalAI "), { "host", "status", "key" })
		T.eq(s.menu.complete("s", "LocalAI s"), { "status" })
		T.eq(s.menu.complete("", "LocalAI host "), { "auto", "local", "add", "remove", "edit", "mac" })
		T.eq(s.menu.complete("m", "LocalAI host remove m"), { "mac" })
		local kinds = s.menu.complete("l", "LocalAI host add x http://x l")
		table.sort(kinds)
		T.eq(kinds, { "llama_cpp", "lm_studio" })
		T.eq(s.menu.complete("", "LocalAI key "), { "local", "mac" })
		T.eq(s.menu.complete("", "LocalAI status "), {})
		T.eq(s.menu.complete("", "LocalAI key remove "), {})
		T.eq(s.menu.complete("", "LocalAI key add x y "), {})
		T.eq(s.menu.complete("", "LocalAI host x y z "), {})
		-- the typed text is plain text, not a pattern
		settings(s, { hosts = { { name = "mac", address = "m" }, { name = "m.x", address = "x" } } })
		T.eq(s.menu.complete("m.", "LocalAI key m."), { "m.x" })
	end)
end)

describe("local_ai interface", function()
	it("offers what the rest of the config uses", function()
		local s = setup()
		T.eq(s.la, {
			avante_providers = s.avante.providers,
			hook_avante = s.avante.hook,
			codecompanion_adapter = s.cc.adapter,
			pick = s.menu.pick,
			command = s.menu.command,
			complete = s.menu.complete,
		})
		-- the settings file lives in the config folder (each machine has its own, git-ignored)
		T.fresh(P)
		T.eq(require(P .. ".hosts").settings_file, vim.fs.joinpath(vim.fn.stdpath("config"), "local-ai.json"))
		-- the host choice is remembered per machine, in Neovim's state folder
		T.eq(require(P .. ".hosts").choice_file, vim.fs.joinpath(vim.fn.stdpath("state"), "local-ai-host.json"))
	end)
end)
