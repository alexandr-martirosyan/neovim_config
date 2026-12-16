-- Fast offline unit tests for the config's own code (tool installer, local AI, neo-tree layout, file references, ...).
-- No network, no plugin manager, nothing installed or changed outside temporary folders.
--
--   nvim --headless -u NONE -i NONE -n -l .github/unit-test/run.lua [--coverage] [name-filter]
--
-- Runs every *_spec.lua in this folder (or those whose name contains the filter). Exit code = number of failures.
-- --coverage prints, for every file in COVERED below, how many of its lines the tests ran and which they missed.
-- Specs use the globals below: describe / it / T (see "helpers").

local script = debug.getinfo(1, "S").source:sub(2)
local here = vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(script, ":p")))
local root = vim.fs.dirname(vim.fs.dirname(here)) -- the config folder
-- Never outlive the caller, never run more than 20 minutes (the whole suite takes about a minute).
local watchdog = dofile(vim.fs.joinpath(vim.fs.dirname(here), "watchdog.lua"))
watchdog.start(vim.env.NVIM_UNIT_SANDBOX and 1200 or 1260)

-- Sealed run: the tests always run in a fresh Neovim whose home, config, data, state and cache folders (and working
-- folder) are an empty temporary folder, so no test, and no mistake in the code under test, can touch your real files
-- (your tools folder, local-ai.json, sessions). Only lazy's plugin folder is passed in, to read the real plugins.
if not vim.env.NVIM_UNIT_SANDBOX then
	local sandbox = vim.fn.tempname()
	local env = { NVIM_UNIT_SANDBOX = sandbox, NVIM_UNIT_LAZY = vim.fs.joinpath(vim.fn.stdpath("data"), "lazy") }
	for name, sub in pairs({
		HOME = "home",
		USERPROFILE = "home",
		XDG_CONFIG_HOME = "config",
		XDG_DATA_HOME = "data",
		XDG_STATE_HOME = "state",
		XDG_CACHE_HOME = "cache",
		LOCALAPPDATA = "localappdata",
		TMPDIR = "tmp",
		TEMP = "tmp",
		TMP = "tmp",
	}) do
		env[name] = vim.fs.joinpath(sandbox, sub)
		vim.fn.mkdir(env[name], "p")
	end
	local cmd = vim.list_extend(
		{ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-n", "-l", vim.fn.fnamemodify(script, ":p") },
		_G.arg or {}
	)
	local proc = vim.system(cmd, {
		env = env,
		cwd = env.HOME,
		timeout = 1200000,
		stdout = function(_, data)
			if data then
				io.stdout:write(data)
			end
		end,
		stderr = function(_, data)
			if data then
				io.stdout:write(data)
			end
		end,
	})
	watchdog.track(proc.pid)
	local code = proc:wait().code
	vim.fn.delete(sandbox, "rf")
	os.exit(code)
end
for _, kind in ipairs({ "config", "data", "state", "cache" }) do
	local dir = vim.fs.normalize(vim.fn.stdpath(kind))
	if dir:sub(1, #vim.env.NVIM_UNIT_SANDBOX) ~= vim.fs.normalize(vim.env.NVIM_UNIT_SANDBOX) then
		io.stdout:write("refusing to run: stdpath('" .. kind .. "') is outside the sealed folder: " .. dir .. "\n")
		os.exit(1)
	end
end
vim.opt.rtp:prepend(root)

-- Real plugins (from lazy's folder) for the parts that hook into them; specs skip what isn't installed.
local lazy_root = vim.env.NVIM_UNIT_LAZY
for _, name in ipairs({ "avante.nvim", "codecompanion.nvim", "plenary.nvim" }) do
	local dir = vim.fs.joinpath(lazy_root, name)
	if vim.uv.fs_stat(dir) then
		vim.opt.rtp:append(dir)
	end
end

local args = _G.arg or {}
local coverage, filter = false, nil
for _, a in ipairs(args) do
	if a == "--coverage" then
		coverage = true
	else
		filter = a
	end
end

-- Files whose coverage is reported (paths relative to the config folder).
local COVERED = {
	"lua/alexander/util/json.lua",
	"lua/alexander/tools/*.lua",
	"lua/alexander/tools/sources/*.lua",
	"lua/alexander/plugins/ai/local_ai/*.lua",
	"lua/alexander/plugins/ai/avante/file_reference.lua",
	"lua/alexander/plugins/neo-tree/keep-layout.lua",
	"lua/alexander/configs/autocmds.lua",
	-- plugin config files with AI-written helpers (the rest of these files is settings, run when they load)
	"lua/alexander/plugins/kulala/kulala.lua",
	"lua/alexander/plugins/nvim-treesitter/nvim-treesitter.lua",
	"lua/alexander/plugins/diagnostics/lsp/mason-lspconfig/init.lua",
	"lua/alexander/plugins/ai/avante/avante.lua",
	"lua/alexander/plugins/diagnostics/conform/formatters/psscriptanalyzer.lua",
	"lua/alexander/plugins/diagnostics/lsp/lspconfig/powershell_es.lua",
	"lua/alexander/plugins/diagnostics/lsp/lspconfig/pyright.lua",
}

---------------------------------------------------------------------------------------------------- helpers

local T = {}
_G.T = T
local restore = {} -- undo actions for the running test

---Deep equality with a readable message.
function T.eq(actual, expected, msg)
	if not vim.deep_equal(actual, expected) then
		error(
			("%sexpected %s\n     got %s"):format(msg and (msg .. ": ") or "", vim.inspect(expected), vim.inspect(actual)),
			2
		)
	end
end

function T.ok(value, msg)
	if not value then
		error(msg or ("expected a true value, got " .. vim.inspect(value)), 2)
	end
	return value
end

---`text` contains `pattern` (plain text unless `lua_pattern`).
function T.has(text, pattern, lua_pattern)
	if type(text) ~= "string" or not text:find(pattern, 1, not lua_pattern) then
		error(("expected %s in %s"):format(vim.inspect(pattern), vim.inspect(text)), 2)
	end
end

---Replace `tbl[key]` for this test (undone afterwards).
function T.stub(tbl, key, value)
	local old = tbl[key]
	tbl[key] = value
	table.insert(restore, function()
		tbl[key] = old
	end)
	return value
end

---Two paths name the same file (macOS writes temporary folders as /var/… and /private/var/…).
function T.same_file(a, b)
	local ra, rb = vim.uv.fs_realpath(a), vim.uv.fs_realpath(b)
	if not ra or ra ~= rb then
		error(("expected the same file:\n     %s\n     %s"):format(tostring(a), tostring(b)), 2)
	end
end

---Set an environment variable for this test.
function T.env(name, value)
	local old = vim.env[name]
	vim.env[name] = value
	table.insert(restore, function()
		vim.env[name] = old
	end)
end

---Unload modules whose name starts with one of `prefixes`, so the next require starts with fresh state.
function T.fresh(...)
	for name in pairs(package.loaded) do
		for _, prefix in ipairs({ ... }) do
			if name == prefix or name:sub(1, #prefix + 1) == prefix .. "." then
				package.loaded[name] = nil
			end
		end
	end
end

---A new empty temporary folder.
function T.tmpdir()
	local dir = vim.fn.tempname()
	vim.fn.mkdir(dir, "p")
	return dir
end

function T.write(path, text)
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	local f = assert(io.open(path, "wb")) -- (text mode would change line ends, and so the size, on Windows)
	f:write(text)
	f:close()
	return path
end

function T.read(path)
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local text = f:read("*a")
	f:close()
	return text
end

---Collect vim.notify messages for this test: returns a list of { msg = …, level = … }.
function T.notifications()
	local list = {}
	T.stub(vim, "notify", function(msg, level)
		list[#list + 1] = { msg = msg, level = level or vim.log.levels.INFO }
	end)
	return list
end

---Answer vim.ui.select / vim.ui.input with the given values in order (a function gets the items and returns one).
function T.answers(list)
	local i = 0
	local prompts = {}
	local function next_answer(items)
		i = i + 1
		local a = list[i]
		if type(a) == "function" then
			return a(items)
		end
		return a
	end
	T.stub(vim.ui, "select", function(items, opts, cb)
		prompts[#prompts + 1] = { prompt = opts and opts.prompt, items = items, opts = opts }
		cb(next_answer(items))
	end)
	T.stub(vim.ui, "input", function(opts, cb)
		prompts[#prompts + 1] = { prompt = opts and opts.prompt }
		cb(next_answer())
	end)
	return prompts
end

---Wait until `fn()` is true (runs the event loop, e.g. for vim.schedule and finished programs).
function T.wait(fn, ms)
	T.ok(vim.wait(ms or 5000, fn, 10), "timed out waiting")
end

T.root = root

---------------------------------------------------------------------------------------------------- runner

local results = { passed = 0, failed = {}, skipped = 0 }
local stack = {}

function _G.describe(name, fn)
	stack[#stack + 1] = name
	fn()
	stack[#stack] = nil
end

function _G.it(name, fn)
	local full = table.concat(stack, " › ") .. " › " .. name
	local ok, err = xpcall(fn, debug.traceback)
	for i = #restore, 1, -1 do
		restore[i]()
	end
	restore = {}
	if ok then
		results.passed = results.passed + 1
	elseif type(err) == "string" and err:find("SKIP:", 1, true) then
		results.skipped = results.skipped + 1
		io.stdout:write("skip " .. full .. " (" .. err:match("SKIP:%s*([^\n]*)") .. ")\n")
	else
		results.failed[#results.failed + 1] = full
		io.stdout:write("FAIL " .. full .. "\n     " .. tostring(err):gsub("\n", "\n     ") .. "\n")
	end
end

---Skip the running test (e.g. a plugin isn't installed here).
function T.skip(reason)
	error("SKIP: " .. reason, 0)
end

-- Coverage: count executed lines of the covered files (LuaJIT's compiler skips line hooks, so it is switched off).
local hits = {}
local prefix = "@" .. root .. "/"
if coverage then
	jit.off()
	debug.sethook(function(event, line)
		if event == "count" then
			return watchdog.check() -- (this hook replaces the watchdog's own)
		end
		local src = debug.getinfo(2, "S").source
		if src:sub(1, #prefix) == prefix then
			local file = src:sub(#prefix + 1)
			hits[file] = hits[file] or {}
			hits[file][line] = true
		end
	end, "l", 100000)
end

local specs = vim.fn.globpath(here, "*_spec.lua", false, true)
table.sort(specs)
for _, spec in ipairs(specs) do
	if not filter or spec:find(filter, 1, true) then
		local ok, err = xpcall(dofile, debug.traceback, spec)
		if not ok then
			results.failed[#results.failed + 1] = spec
			io.stdout:write("FAIL loading " .. spec .. "\n     " .. tostring(err) .. "\n")
		end
	end
end

if coverage then
	debug.sethook()
	-- Lines that hold code, from LuaJIT's bytecode line information (every function in the file, nested ones too).
	local util = require("jit.util")
	local function code_lines(fn, lines, seen)
		if seen[fn] then
			return
		end
		seen[fn] = true
		local info = util.funcinfo(fn)
		for pc = 1, (info.bytecodes or 1) - 1 do
			local l = util.funcinfo(fn, pc).currentline
			if l and l > 0 then
				lines[l] = true
			end
		end
		for k = -1, -100000, -1 do
			local c = util.funck(fn, k)
			if c == nil then
				break
			end
			if type(c) == "proto" then
				code_lines(c, lines, seen)
			end
		end
	end
	io.stdout:write("\ncoverage (lines run / lines with code):\n")
	local total_hit, total = 0, 0
	for _, pattern in ipairs(COVERED) do
		local files = vim.fn.globpath(root, pattern, false, true)
		table.sort(files)
		for _, path in ipairs(files) do
			local rel = path:sub(#root + 2)
			local chunk = loadfile(path)
			local lines = {}
			code_lines(chunk, lines, {})
			local n, hit, missed = 0, 0, {}
			for l in pairs(lines) do
				n = n + 1
				if hits[rel] and hits[rel][l] then
					hit = hit + 1
				else
					missed[#missed + 1] = l
				end
			end
			table.sort(missed)
			total, total_hit = total + n, total_hit + hit
			io.stdout:write(
				("  %5.1f%%  %3d/%-3d  %s%s\n"):format(
					n > 0 and 100 * hit / n or 100,
					hit,
					n,
					rel,
					#missed > 0 and ("  missed: " .. table.concat(missed, ",")) or ""
				)
			)
		end
	end
	io.stdout:write(("  %5.1f%%  total\n"):format(total > 0 and 100 * total_hit / total or 100))
end

io.stdout:write(("\n%d passed, %d failed, %d skipped\n"):format(results.passed, #results.failed, results.skipped))
os.exit(#results.failed)
