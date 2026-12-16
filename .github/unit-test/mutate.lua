-- Do the unit tests notice mistakes? Makes one small change at a time to a file (a "mutant": == ↔ ~=, and ↔ or,
-- true ↔ false, < ↔ <=, + ↔ -, a removed `not`, an emptied string, a skipped `return`), runs the tests, and lists every
-- change no test caught. The file is always put back, also when interrupted (then it is restored on the next run).
--
--   nvim --headless -u NONE -i NONE -n -l .github/unit-test/mutate.lua <file> <spec-filter> [first-line] [last-line]
--   nvim --headless -u NONE -i NONE -n -l .github/unit-test/mutate.lua --all [parallel-jobs]
--
-- e.g. mutate.lua lua/alexander/plugins/ai/local_ai/models.lua local_ai
-- --all: every file in ALL below, up to `parallel-jobs` (default 4) at a time, each in its own temporary copy of the
-- config (a change in one file must not disturb the tests of another). This process starts and supervises the workers
-- itself (no shell job runner): when it ends or is stopped, every worker and test run stops too (.github/watchdog.lua).
-- A change whose test run hits the 30-second limit (an endless loop) counts as caught and is listed as "endless loop".
-- A surviving change is either a gap in the tests or a change that makes no difference (then explain it in a test or
-- in the code); MIGRATION_NOTES lists the known ones.
local script = debug.getinfo(1, "S").source:sub(2)
local here = vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(script, ":p")))
local root = vim.fs.dirname(vim.fs.dirname(here))
-- Never outlive the caller; at most 90 minutes for --all (about 15 minutes normally), 60 for one file; each test run
-- below has its own 30-second limit.
local watchdog = dofile(vim.fs.joinpath(vim.fs.dirname(here), "watchdog.lua"))
watchdog.start((_G.arg or {})[1] == "--all" and 5400 or 3600)
local args = _G.arg or {}

-- (file, spec filter) for --all: every AI-written file with logic, and the plugin files with AI-written helpers.
-- Not here: kulala/kulala.lua and ai/avante/avante.lua — almost all of them is the owner's settings (values a test can't
-- judge; the snapshot checks them), which made ~400 useless runs. Their helper functions are covered by the unit tests;
-- break-test those lines with the single-file form and a line range when they change.
local ALL = {
	{ "lua/alexander/util/json.lua", "tools" },
	{ "lua/alexander/tools/util.lua", "tools" },
	{ "lua/alexander/tools/platform.lua", "tools" },
	{ "lua/alexander/tools/launchers.lua", "tools" },
	{ "lua/alexander/tools/status.lua", "tools" },
	{ "lua/alexander/tools/operations.lua", "tools" },
	{ "lua/alexander/tools/window.lua", "tools" },
	{ "lua/alexander/tools/health.lua", "tools" },
	{ "lua/alexander/tools/init.lua", "tools" },
	{ "lua/alexander/tools/sources/init.lua", "tools" },
	{ "lua/alexander/tools/sources/npm.lua", "tools" },
	{ "lua/alexander/tools/sources/pypi.lua", "tools" },
	{ "lua/alexander/tools/sources/github.lua", "tools" },
	{ "lua/alexander/plugins/ai/local_ai/servers.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/local_ai/hosts.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/local_ai/models.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/local_ai/avante.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/local_ai/codecompanion.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/local_ai/menu.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/local_ai/init.lua", "local_ai" },
	{ "lua/alexander/plugins/ai/avante/file_reference.lua", "file_reference" },
	{ "lua/alexander/plugins/neo-tree/keep-layout.lua", "keep_layout" },
	{ "lua/alexander/configs/autocmds.lua", "autocmds" },
	{ "lua/alexander/plugins/nvim-treesitter/nvim-treesitter.lua", "plugin_glue" },
	{ "lua/alexander/plugins/diagnostics/lsp/mason-lspconfig/init.lua", "plugin_glue" },
	{ "lua/alexander/plugins/diagnostics/conform/formatters/psscriptanalyzer.lua", "powershell" },
}

-- Copy the config (without .git) into `to`.
local function copy_tree(from, to)
	vim.fn.mkdir(to, "p")
	for name, kind in vim.fs.dir(from) do
		if name ~= ".git" then
			local a, b = vim.fs.joinpath(from, name), vim.fs.joinpath(to, name)
			if kind == "directory" then
				copy_tree(a, b)
			elseif kind == "file" then
				assert(vim.uv.fs_copyfile(a, b))
			end
		end
	end
end

if args[1] == "--all" then
	local jobs = tonumber(args[2]) or 4
	local queue, running, results = vim.deepcopy(ALL), 0, {}
	local base = vim.fn.tempname()
	local function start_next()
		while running < jobs and #queue > 0 do
			local target = table.remove(queue, 1)
			local copy = vim.fs.joinpath(base, tostring(#ALL - #queue))
			copy_tree(root, copy)
			running = running + 1
			local proc = vim.system({
				vim.v.progpath,
				"--headless",
				"-u",
				"NONE",
				"-i",
				"NONE",
				"-n",
				"-l",
				vim.fs.joinpath(copy, ".github", "unit-test", "mutate.lua"),
				target[1],
				target[2],
			}, { text = true, cwd = copy }, function(res)
				vim.schedule(function()
					results[#results + 1] = { target = target[1], out = res.stdout or "" }
					io.stdout:write((res.stdout or ""):match("[^\n]*changes tried[^\n]*") or (target[1] .. ": failed"), "\n")
					io.stdout:flush()
					vim.fn.delete(copy, "rf")
					running = running - 1
					start_next()
				end)
			end)
			watchdog.track(proc.pid)
		end
	end
	start_next()
	vim.wait(5400 * 1000, function()
		return running == 0 and #queue == 0
	end, 200)
	vim.fn.delete(base, "rf")
	io.stdout:write("\nNot caught (by file):\n")
	local total = 0
	table.sort(results, function(a, b)
		return a.target < b.target
	end)
	for _, r in ipairs(results) do
		for line in r.out:gmatch("[^\n]+") do
			if line:find("not caught", 1, true) or line:find("endless loop", 1, true) then
				io.stdout:write(r.target, " ", vim.trim(line), "\n")
				total = total + (line:find("not caught", 1, true) and 1 or 0)
			end
		end
	end
	os.exit(total > 0 and 1 or 0)
end

local rel, filter = args[1], args[2]
local first, last = tonumber(args[3]) or 1, tonumber(args[4]) or math.huge
if not rel or not filter then
	io.stdout:write("usage: mutate.lua <file> <spec-filter> [first-line] [last-line]\n")
	os.exit(2)
end
local path = vim.fs.joinpath(root, rel)
local backup = path .. ".mutate-backup"

local function read(p)
	local f = assert(io.open(p, "rb"))
	local t = f:read("*a")
	f:close()
	return t
end
local function write(p, t)
	local f = assert(io.open(p, "wb"))
	f:write(t)
	f:close()
end

if vim.uv.fs_stat(backup) then -- an earlier run was interrupted
	write(path, read(backup))
	os.remove(backup)
	io.stdout:write("restored " .. rel .. " from an interrupted run\n")
end
local original = read(path)
write(backup, original)

-- Exit code of the test run (124 = stopped by the 30-second limit: the change caused an endless loop or a hang).
local function run_tests(show) -- show: print the test output (when they fail before any change)
	local proc = vim.system({
		vim.v.progpath,
		"--headless",
		"-u",
		"NONE",
		"-i",
		"NONE",
		"-n",
		"-l",
		vim.fs.joinpath(here, "run.lua"),
		filter,
	}, { text = true, timeout = 30000 })
	watchdog.track(proc.pid)
	local res = proc:wait()
	watchdog.untrack(proc.pid)
	if res.code == 124 or (res.signal and res.signal ~= 0) then
		return 124
	end
	if show and res.code ~= 0 then
		io.stdout:write((res.stdout or ""):gsub("\n%s+%[C%][^\n]*", ""), "\n")
	end
	return res.code
end

if run_tests(true) ~= 0 then
	write(path, original)
	os.remove(backup)
	io.stdout:write("the tests fail without any change; fix them first\n")
	os.exit(2)
end

-- Changes tried on each line (Lua patterns; each match is changed on its own).
local OPERATORS = {
	{ "==", "~=" },
	{ "~=", "==" },
	{ "%f[%w]and%f[%W]", "or" },
	{ "%f[%w]or%f[%W]", "and" },
	{ "%f[%w]true%f[%W]", "false" },
	{ "%f[%w]false%f[%W]", "true" },
	{ "%f[%w]not ", "" },
	{ "<=", "<" },
	{ ">=", ">" },
	{ "([^<])<([^=<])", "%1<=%2" },
	{ "([^>%-])>([^=>])", "%1>=%2" },
	{ " %+ 1", " - 1" },
	{ " %- 1", " + 1" },
	{ '"[^"]+"', '""' },
	{ "^(%s*)return ", "%1do return end; return " },
}

local lines = vim.split(original, "\n", { plain = true })
local tried, survived, endless = 0, {}, {}
for n, line in ipairs(lines) do
	local code = line:gsub("%-%-.*$", "") -- not inside comments
	if n >= first and n <= last and code:find("%S") then
		for _, op in ipairs(OPERATORS) do
			local start = 1
			while true do
				local s, e = code:find(op[1], start)
				if not s then
					break
				end
				local mutated_line = line:sub(1, s - 1) .. line:sub(s, e):gsub(op[1], op[2], 1) .. line:sub(e + 1)
				start = e + 1
				if mutated_line ~= line then
					local copy = vim.list_extend({}, lines)
					copy[n] = mutated_line
					local text = table.concat(copy, "\n")
					if loadstring(text) then -- only changes that still compile
						write(path, text)
						tried = tried + 1
						local code = run_tests()
						if code == 0 then
							survived[#survived + 1] = ("%d: %s"):format(n, vim.trim(mutated_line))
						elseif code == 124 then
							endless[#endless + 1] = ("%d: %s"):format(n, vim.trim(mutated_line))
						end
					end
				end
			end
		end
	end
end
write(path, original)
os.remove(backup)

io.stdout:write(("%s: %d changes tried, %d caught, %d not caught\n"):format(rel, tried, tried - #survived, #survived))
for _, s in ipairs(endless) do
	io.stdout:write("  caught (endless loop)  " .. s .. "\n")
end
for _, s in ipairs(survived) do
	io.stdout:write("  not caught  " .. s .. "\n")
end
os.exit(#survived > 0 and 1 or 0)
