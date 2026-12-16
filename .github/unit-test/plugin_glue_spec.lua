-- AI-written helpers inside the plugin config files: Kulala on Windows, Treesitter parsers and colours, starting
-- language servers found outside Mason, Avante's fresh model lists and its add-file key. The plugins themselves are
-- replaced by small fakes (package.loaded), so only this config's own logic runs.

describe("kulala helpers", function()
	local NAME = "alexander.plugins.kulala.kulala"

	it("downloads Kulala's x86_64 core on Windows on ARM until a native build is listed", function()
		T.fresh(NAME)
		local kulala = require(NAME)
		local platform = require("alexander.tools.platform")
		local system = { "darwin", "arm64" }
		T.stub(platform, "platform", function()
			return system[1], system[2]
		end)
		T.eq(kulala.use_x64_core_on_windows_arm(), false)
		system = { "win", "x64" }
		T.eq(kulala.use_x64_core_on_windows_arm(), false)
		system = { "win", "arm64" }
		local backend = {
			get_release_bin_name = function()
				return "kulala-core-windows-aarch64.exe"
			end,
		}
		local checksums = { ["kulala-core-windows-x86_64.exe"] = "abc" }
		T.stub(package.loaded, "kulala.backend", backend)
		T.stub(package.loaded, "kulala.globals.versions.backend_checksums", checksums)
		T.eq(kulala.use_x64_core_on_windows_arm(), true)
		T.eq(backend.get_release_bin_name(), "kulala-core-windows-x86_64.exe")
		checksums["kulala-core-windows-aarch64.exe"] = "def" -- a native build appears
		T.eq(backend.get_release_bin_name(), "kulala-core-windows-aarch64.exe")
	end)

	it("points Kulala's core at Git's certificate list on Windows", function()
		T.fresh(NAME)
		local kulala = require(NAME)
		-- (on real Windows vim.fs.joinpath also turns \ into /)
		local in_programs = vim.fs.joinpath("D:/Programs\\Git", "usr/ssl/certs/ca-bundle.crt")
		local in_default = vim.fs.joinpath("C:\\Program Files\\Git", "clangarm64/etc/ssl/certs/ca-bundle.crt")
		T.env("SSL_CERT_FILE", nil)
		T.env("CURL_CA_BUNDLE", nil)
		local win = 0
		T.stub(vim.fn, "has", function(f)
			return f == "win32" and win or 0
		end)
		T.eq(kulala.ca_bundle_on_windows(), nil) -- not Windows
		win = 1
		local exists = {}
		T.stub(vim.fn, "filereadable", function(p)
			return exists[p] and 1 or 0
		end)
		T.stub(vim.fn, "exepath", function()
			return "C:/Git/cmd/git.exe"
		end)
		T.env("ProgramFiles", "D:/Programs")
		T.eq(kulala.ca_bundle_on_windows(), nil) -- no bundle anywhere
		exists[in_programs] = true
		T.eq(kulala.ca_bundle_on_windows(), in_programs)
		T.eq({ vim.env.SSL_CERT_FILE, vim.env.CURL_CA_BUNDLE }, {
			in_programs,
			in_programs,
		})
		T.eq(kulala.ca_bundle_on_windows(), nil) -- already set: left alone
		vim.env.SSL_CERT_FILE = nil
		vim.env.CURL_CA_BUNDLE = "x"
		T.eq(kulala.ca_bundle_on_windows(), nil)
		vim.env.CURL_CA_BUNDLE = nil
		exists["C:/Git/mingw64/etc/ssl/certs/ca-bundle.crt"] = true -- Git found on the search path comes first
		T.eq(kulala.ca_bundle_on_windows(), "C:/Git/mingw64/etc/ssl/certs/ca-bundle.crt")
		vim.env.SSL_CERT_FILE, vim.env.CURL_CA_BUNDLE = nil, nil
		vim.fn.exepath = function()
			return ""
		end
		T.env("ProgramFiles", nil)
		exists[in_default] = true
		T.eq(kulala.ca_bundle_on_windows(), in_default)
	end)

	it("sets up Kulala after both helpers", function()
		T.fresh(NAME)
		local kulala = require(NAME)
		local order = {}
		T.stub(kulala, "use_x64_core_on_windows_arm", function()
			order[#order + 1] = "x64"
		end)
		T.stub(kulala, "ca_bundle_on_windows", function()
			order[#order + 1] = "ca"
		end)
		T.stub(package.loaded, "kulala", {
			setup = function(opts)
				order[#order + 1] = opts
			end,
		})
		kulala.config(nil, "opts")
		T.eq(order, { "x64", "ca", "opts" })
	end)
end)

describe("treesitter helpers", function()
	local NAME = "alexander.plugins.nvim-treesitter.nvim-treesitter"

	-- A fake nvim-treesitter: install/update record what they were asked; tasks finish at once.
	local function fake_ts(err)
		local calls = {}
		local function task(name)
			return function(...)
				calls[#calls + 1] = { name, ... }
				return {
					wait = function() end,
					await = function(_, cb)
						cb(err)
					end,
				}
			end
		end
		local ts = {
			install = task("install"),
			update = task("update"),
			setup = function(opts)
				calls[#calls + 1] = { "setup", opts }
			end,
			get_available = function()
				return { "lua", "rust" }
			end,
			get_installed = function()
				return { "lua", "kulala_http", "rust" }
			end,
		}
		T.stub(package.loaded, "nvim-treesitter", ts)
		return calls
	end

	it("installs every parser, or the ones a test machine lists", function()
		T.env("NVIM_TS_PARSERS", nil)
		T.fresh(NAME)
		T.eq(require(NAME).parsers, "all")
		T.env("NVIM_TS_PARSERS", "lua,, vim ,json,")
		T.fresh(NAME)
		T.eq(require(NAME).parsers, { "lua", "vim", "json" })
		T.env("NVIM_TS_PARSERS", "")
		T.fresh(NAME)
		T.eq(require(NAME).parsers, "all")
	end)

	it("builds the parsers and updates only those nvim-treesitter manages", function()
		T.env("NVIM_TS_PARSERS", nil)
		T.fresh(NAME)
		local calls = fake_ts()
		require(NAME).build()
		T.eq(calls[1], { "install", "all" })
		T.eq(calls[2], { "update", { "lua", "rust" } }) -- not Kulala's kulala_http
	end)

	it("builds missing parsers once, in the background, only with a screen", function()
		T.fresh(NAME)
		local ts = require(NAME)
		local state = T.tmpdir()
		local stdpath = vim.fn.stdpath
		T.stub(vim.fn, "stdpath", function(what)
			return what == "state" and state or stdpath(what)
		end)
		local deferred
		T.stub(vim, "defer_fn", function(fn)
			deferred = fn
		end)
		local uis = {}
		T.stub(vim.api, "nvim_list_uis", function()
			return uis
		end)
		local notes = T.notifications()
		local calls = fake_ts()
		ts.install_missing_once()
		deferred() -- headless: nothing
		T.eq(#calls, 0)
		uis = { {} }
		deferred()
		T.eq(notes[1].msg, "Treesitter: building missing parsers in the background…")
		T.eq(calls[1], { "install", "all", { summary = true } })
		T.ok(vim.uv.fs_stat(state .. "/treesitter-install-all.done"), "stamp written")
		deferred = nil
		ts.install_missing_once() -- stamp: never again
		T.eq(deferred, nil)
		-- interrupted: no stamp, tried again next time
		os.remove(state .. "/treesitter-install-all.done")
		calls = fake_ts("interrupted")
		ts.install_missing_once()
		deferred()
		T.eq(vim.uv.fs_stat(state .. "/treesitter-install-all.done"), nil)
		-- a stamp that can't be written changes nothing
		vim.fn.stdpath = function(what)
			return what == "state" and (state .. "/missing-folder") or stdpath(what)
		end
		calls = fake_ts()
		ts.install_missing_once()
		deferred()
	end)

	it("colours files with Treesitter, chat buffers as Markdown, and keeps Vim colours otherwise", function()
		T.fresh(NAME)
		local ts = require(NAME)
		local calls = fake_ts()
		T.stub(ts, "install_missing_once", function() end)
		ts.config(nil, { x = 1 })
		T.eq(calls[1], { "setup", { x = 1 } })
		for _, ft in ipairs({ "Avante", "codecompanion", "kulala_ui" }) do
			T.eq(vim.treesitter.language.get_lang(ft), "markdown", ft)
		end
		local started = {}
		T.stub(vim.treesitter, "start", function(buf, lang)
			started[#started + 1] = lang
		end)
		local function open(ft, buftype)
			local buf = vim.api.nvim_create_buf(true, false)
			vim.bo[buf].buftype = buftype or ""
			vim.api.nvim_buf_call(buf, function()
				vim.bo[buf].filetype = ft
			end)
			return buf
		end
		local lua_buf = open("lua")
		T.eq(started, { "lua" })
		local expected = vim.treesitter.query.get("lua", "indents") and "v:lua.require'nvim-treesitter'.indentexpr()" or ""
		T.eq(vim.bo[lua_buf].indentexpr, expected)
		open("codecompanion", "nofile") -- a chat buffer: Markdown
		T.eq(started[2], "markdown")
		open("lua", "nofile") -- another special buffer: skipped
		open("no-such-language-xyz")
		vim.treesitter.language.register("no_parser_lang_xyz", "fake_ft_xyz")
		open("fake_ft_xyz") -- no parser installed
		local files = vim.treesitter.query.get_files
		T.stub(vim.treesitter.query, "get_files", function()
			return { "x" } -- (even if highlight files were found, a missing parser stops it)
		end)
		open("fake_ft_xyz")
		vim.treesitter.query.get_files = files
		local get_lang = vim.treesitter.language.get_lang
		T.stub(vim.treesitter.language, "get_lang", function()
			return nil -- (only for an empty filetype, which never fires FileType: a safety check)
		end)
		open("lua")
		vim.treesitter.language.get_lang = get_lang
		T.eq(#started, 2)
		-- a parser without highlight rules keeps Vim's colours
		T.stub(vim.treesitter.query, "get_files", function()
			return {}
		end)
		open("lua")
		T.eq(#started, 2)
		vim.treesitter.query.get_files = function()
			return { "x" }
		end
		-- Treesitter indents the file only where the language has indent rules
		local has_indents = false
		T.stub(vim.treesitter.query, "get", function()
			return has_indents and {} or nil
		end)
		T.eq(vim.bo[open("lua")].indentexpr, "")
		has_indents = true
		T.eq(vim.bo[open("lua")].indentexpr, "v:lua.require'nvim-treesitter'.indentexpr()")
		vim.cmd("silent! %bwipeout!")
	end)
end)

describe("language servers found outside Mason", function()
	local NAME = "alexander.plugins.diagnostics.lsp.mason-lspconfig"

	it("starts every approved server whose program is found, and configures them", function()
		T.fresh(NAME)
		local bridge = require(NAME)
		local enabled = {}
		T.stub(vim.lsp, "enable", function(name)
			enabled[#enabled + 1] = name
		end)
		local configs = {
			found = { cmd = { vim.v.progpath } },
			missing = { cmd = { "no-such-server-xyz" } },
			fn = { cmd = function() end },
		}
		T.stub(
			vim.lsp,
			"config",
			setmetatable({}, {
				__index = function(_, k)
					return configs[k]
				end,
				__call = function(_, name, cfg)
					configs[name] = vim.tbl_extend("force", configs[name] or {}, cfg)
				end,
			})
		)
		configs.fn_found = { cmd = function() end, program = vim.v.progpath } -- program named by the server's file
		configs.fn_missing = { cmd = function() end, program = "no-such-program-xyz" }
		configs.empty = { cmd = {} }
		bridge.enabled = { "found", "missing", "fn", "unknown", "fn_found", "fn_missing", "empty" }
		bridge.enable_found()
		T.eq(enabled, { "found", "fn", "fn_found" })
		bridge.enabled = nil
		bridge.enable_found()
		T.eq(#enabled, 3)
		-- config: overrides from lspconfig/<server>.lua, disabled servers left out, mason-lspconfig told which
		enabled = {}
		local setup_opts
		T.stub(package.loaded, "alexander.plugins.diagnostics.lsp.mason.settings", {
			servers = { "lua_ls", "found", "off" },
			enable_circom = true,
		})
		T.stub(package.loaded, "alexander.plugins.diagnostics.lsp.lspconfig", { disabled_servers = { off = true } })
		T.stub(package.loaded, "mason-lspconfig", {
			setup = function(opts)
				setup_opts = opts
			end,
		})
		T.stub(package.loaded, "alexander.plugins.diagnostics.lsp.lspconfig.circom-lsp", { cmd = { "circom-lsp" } })
		bridge.config()
		T.eq(configs["circom-lsp"].cmd, { "circom-lsp" })
		T.eq(setup_opts, { ensure_installed = {}, automatic_enable = { "lua_ls", "found" } })
		T.eq(bridge.enabled, { "lua_ls", "found" })
		T.ok(configs.lua_ls and configs.lua_ls.settings, "lua_ls settings from lspconfig/lua_ls.lua")
		T.ok(vim.tbl_contains(enabled, "circom-lsp"))
		T.ok(vim.tbl_contains(enabled, "found"))
		-- Circom stays off unless enable_circom is set, and when it is listed as disabled
		for _, case in ipairs({
			{ enable_circom = false, disabled = {} },
			{ enable_circom = true, disabled = { ["circom-lsp"] = true } },
		}) do
			enabled = {}
			package.loaded["alexander.plugins.diagnostics.lsp.mason.settings"] =
				{ servers = {}, enable_circom = case.enable_circom }
			package.loaded["alexander.plugins.diagnostics.lsp.lspconfig"] = { disabled_servers = case.disabled }
			bridge.config()
			T.ok(not vim.tbl_contains(enabled, "circom-lsp"), vim.inspect(case))
		end
	end)
end)

describe("avante helpers", function()
	local NAME = "alexander.plugins.ai.avante.avante"

	it("gives Avante the full path of the agent programs on Windows", function()
		T.fresh(NAME, "alexander.plugins.ai.local_ai")
		local avante = require(NAME)
		local win, found = 0, "C:\\npm"
		T.stub(vim.fn, "has", function(f)
			return f == "win32" and win or 0
		end)
		T.stub(vim.fn, "exepath", function(name)
			return found ~= "" and (found .. "\\" .. name .. ".cmd") or ""
		end)
		T.eq(avante.program("codex-acp"), "codex-acp") -- not Windows: the plain name
		win = 1
		T.eq(avante.program("codex-acp"), "C:\\npm\\codex-acp.cmd")
		found = "" -- not installed: the plain name (Avante then reports it)
		T.eq(avante.program("claude-agent-acp"), "claude-agent-acp")
		-- the settings use it
		T.fresh(NAME, "alexander.plugins.ai.local_ai")
		found = "C:\\npm"
		local opts = require(NAME).opts.acp_providers
		T.eq(
			{ opts.codex.command, opts["claude-code"].command },
			{ "C:\\npm\\codex-acp.cmd", "C:\\npm\\claude-agent-acp.cmd" }
		)
	end)

	it("makes every model picker ask for a fresh list", function()
		T.fresh(NAME, "alexander.plugins.ai.local_ai")
		local avante = require(NAME)
		local seen
		local selector = {
			open = function(...)
				seen = { ... }
			end,
		}
		T.stub(package.loaded, "avante.model_selector", selector)
		avante.fresh_model_lists()
		selector.open(true, 50, false, "query")
		T.eq(seen, { true, 50, true, "query" })
		local notes = T.notifications()
		T.stub(package.loaded, "avante.model_selector", { open = 5 })
		avante.fresh_model_lists()
		T.has(notes[1].msg, "model lists are no longer refreshed")
	end)

	it("sets Avante up with the local AI hook and fresh lists", function()
		T.fresh(NAME, "alexander.plugins.ai.local_ai")
		local avante = require(NAME)
		local order = {}
		T.stub(package.loaded, "avante", {
			setup = function()
				order[#order + 1] = "setup"
			end,
		})
		T.stub(require("alexander.plugins.ai.local_ai"), "hook_avante", function()
			order[#order + 1] = "hook"
		end)
		T.stub(avante, "fresh_model_lists", function()
			order[#order + 1] = "fresh"
		end)
		avante.config(nil, {})
		T.eq(order, { "setup", "hook", "fresh" })
	end)

	it("adds or removes the current file with <leader>iaF and opens references with gR", function()
		T.fresh(NAME, "alexander.plugins.ai.local_ai")
		local avante = require(NAME)
		local key
		for _, k in ipairs(avante.keys) do
			if k[1] == "<leader>iaF" then
				key = k[2]
			end
		end
		local notes = T.notifications()
		local sidebar = nil
		T.stub(package.loaded, "avante", {
			get = function()
				return sidebar
			end,
		})
		key()
		T.eq(notes[1].msg, "Open the Avante sidebar first to add this file")
		local files, added = {}, true
		sidebar = {
			is_open = function()
				return true
			end,
			file_selector = {
				selected_filepaths = files,
				add_current_buffer = function()
					if added == nil then
						return false
					end
					if added then
						files[#files + 1] = "a.lua"
					else
						table.remove(files)
					end
					return true
				end,
			},
		}
		key()
		T.eq(notes[2].msg, "Added current file to Avante")
		added = false
		key()
		T.eq(notes[3].msg, "Removed current file from Avante")
		added = nil
		key()
		T.eq(notes[4].msg, "This buffer is not a file")
		-- gR in the Avante window
		avante.init()
		local opened = 0
		T.stub(require("alexander.plugins.ai.avante.file_reference"), "open_under_cursor", function()
			opened = opened + 1
		end)
		vim.cmd("enew")
		vim.bo.filetype = "Avante"
		vim.api.nvim_feedkeys("gR", "x", false)
		T.eq(opened, 1)
		vim.cmd("silent! %bwipeout!")
	end)
end)

describe("plugin key actions", function()
	-- Every key whose action is a function calls the plugin it belongs to (the plugin is a fake that records calls).
	local function press_all(keys, fakes)
		local calls = {}
		for name in pairs(fakes) do
			T.stub(
				package.loaded,
				name,
				setmetatable({}, {
					__index = function(_, fn)
						return function(...)
							calls[#calls + 1] = { name .. "." .. fn, ... }
						end
					end,
				})
			)
		end
		for _, key in pairs(keys) do
			if type(key[2]) == "function" then
				key[2]()
			end
		end
		return calls
	end

	it("Kulala", function()
		T.fresh("alexander.plugins.kulala.kulala")
		local kulala = require("alexander.plugins.kulala.kulala")
		local calls = press_all(kulala.opts.global_keymaps, { kulala = true })
		local names = vim.tbl_map(function(c)
			return c[1]
		end, calls)
		table.sort(names)
		T.eq(names, { "kulala.run", "kulala.run", "kulala.run_all" })
	end)

	it("Avante", function()
		T.fresh("alexander.plugins.ai.avante.avante", "alexander.plugins.ai.local_ai")
		local avante = require("alexander.plugins.ai.avante.avante")
		local keys = vim.tbl_filter(function(k)
			return k[1] ~= "<leader>iaF" -- tested above
		end, avante.keys)
		local calls = press_all(keys, { ["avante.api"] = true })
		T.eq(calls, { { "avante.api.ask", { new_chat = true } }, { "avante.api.zen_mode" } })
	end)
end)

describe("format key (<leader>fm)", function()
	local NAME = "alexander.plugins.diagnostics.conform"

	it("shows why formatting failed, on every press, and nothing when it worked", function()
		local key = require(NAME).keys[1]
		T.eq(key[1], "<leader>fm")
		local result, quiet
		T.stub(package.loaded, "conform", {
			format = function(opts, callback)
				quiet = opts.quiet
				callback(result)
			end,
		})
		local shown = {}
		T.stub(vim, "notify", function(msg)
			shown[#shown + 1] = msg
		end)
		key[2]()
		T.eq({ shown, quiet }, { {}, true }, "no second message from conform")
		result = "Formatter 'black' error: cannot parse"
		key[2]()
		key[2]()
		T.eq(shown, { result, result })
	end)
end)
