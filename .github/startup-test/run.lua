-- Startup test: how plugins load and whether the file plugins work, with a real (fake) screen, on any system.
-- Starts Neovim with this config (headless, controlled over RPC) and sends UIEnter the way a terminal's screen does,
-- so plugins load exactly as in a terminal. Changes nothing: each start gets an empty temporary state folder and its own
-- data folder (see sealed_data: your plugins and tools, but not your sessions).
--
--   nvim --headless -u NONE -i NONE -n -l .github/startup-test/run.lua
--
-- Checks:
--   1. start screen (`nvim`), `nvim <file>` and `nvim <folder>`: plugins that must wait for a file are not loaded;
--   2. the file plugins (git signs, indent guides, folds, word highlight, TODO highlight) work on a file opened at
--      start, opened later from the start screen, and restored by a session;
-- and shows the startup time of each (lazy.nvim's measurement; it depends on the machine, so it is not checked).
-- Exit code = number of failures.
local script = debug.getinfo(1, "S").source:sub(2)
local here = vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(script, ":p")))
-- The config folder being tested: this one, or STARTUP_TEST_CONFIG (another copy, e.g. to compare before/after).
local config = vim.env.STARTUP_TEST_CONFIG or vim.fs.dirname(vim.fs.dirname(here))
-- Never outlive the caller, at most 10 minutes; every started Neovim is stopped with the test. (A started Neovim also
-- quits by itself when this process goes away: its only connection, the RPC pipe, closes.)
local watchdog = dofile(vim.fs.joinpath(vim.fs.dirname(here), "watchdog.lua"))
watchdog.start(600)
local failures = 0

local function say(s)
	io.stdout:write(s, "\n")
end
local function fail(s)
	failures = failures + 1
	say("FAIL " .. s)
end

-- Plugins that only make sense with a file: they must not load for the start screen or a folder. (gitsigns is not in
-- the list: barbar, which loads at startup, lists it as a dependency, as barbar's docs say.)
local FILE_PLUGINS = { "indent-blankline.nvim", "nvim-ufo", "vim-illuminate", "todo-comments.nvim" }

-- Sealed starts: Neovim's data folder holds your plugins and tools, but also auto-session's saved sessions. Each start
-- gets its own data folder with links to everything in yours except the sessions, so the test neither restores nor
-- saves your sessions. (Folders are linked — junctions on Windows, no admin rights needed — and files copied.)
-- Windows calls the folder <name>-data.
local real_data = vim.fn.stdpath("data")
local data_name = vim.fs.basename(config) .. (vim.fn.has("win32") == 1 and "-data" or "")
local links = {}
local function sealed_data()
	local home = vim.fn.tempname()
	local data = vim.fs.joinpath(home, data_name)
	vim.fn.mkdir(vim.fs.joinpath(data, "sessions"), "p")
	for _, name in ipairs(vim.fn.readdir(real_data)) do
		if name ~= "sessions" then
			local from = vim.fs.joinpath(real_data, name)
			local to = vim.fs.joinpath(data, name)
			if vim.fn.isdirectory(from) == 1 then
				assert(vim.uv.fs_symlink(from, to, { dir = true, junction = true }))
				links[#links + 1] = to
			else
				assert(vim.uv.fs_copyfile(from, to)) -- (a file link needs admin rights on Windows)
			end
		end
	end
	return home
end
-- Remove the links (never what they point to) before Neovim clears its temporary folder.
local function remove_links()
	for _, link in ipairs(links) do
		vim.uv.fs_unlink(link)
	end
end
-- Loaded on first use only: never at startup. (Trouble also loads when a language server attaches to a file: it
-- feeds the statusline symbols.)
local ON_USE = { "telescope.nvim", "nvim-dap", "avante.nvim", "codecompanion.nvim", "conform.nvim" }

-- The probe runs inside the started Neovim: what is loaded, and what the file plugins did to the current buffer.
local PROBE = [[
local buf = vim.api.nvim_get_current_buf()
local ns = vim.api.nvim_get_namespaces()
local function marks(name)
	return ns[name] and #vim.api.nvim_buf_get_extmarks(buf, ns[name], 0, -1, {}) or 0
end
local loaded = {}
for _, p in pairs(require("lazy.core.config").plugins) do
	local r = p._.loaded
	if r then
		local why = r.event or r.ft or r.keys or r.cmd or (r.plugin and ("dependency of " .. r.plugin))
			or (r.require and "require") or (r.start and "start") or "?"
		loaded[p.name] = type(why) == "table" and table.concat(why, " ") or tostring(why)
	end
end
return {
	ms = require("lazy").stats().startuptime,
	loaded = loaded,
	file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t"),
	gitsigns = vim.b[buf].gitsigns_status_dict ~= nil,
	ibl = package.loaded.ibl ~= nil and marks("indent_blankline") > 0,
	ufo = package.loaded.ufo ~= nil and require("ufo").hasAttached(buf) == true,
	foldlevel = vim.wo.foldlevel,
	illuminate = package.loaded.illuminate ~= nil,
	todo = marks("todo-comments") > 0,
}
]]

-- Start this config with `args` in folder `cwd`, attach a screen, wait for VeryLazy + `settle` ms, run `steps`
-- (Lua run inside, in order, each followed by `settle` ms), then return the probe's answer.
local function start(args, opts)
	opts = opts or {}
	local ready_file = vim.fn.tempname()
	local env = {
		STARTUP_TEST_READY = ready_file,
		XDG_CONFIG_HOME = vim.fs.dirname(config),
		XDG_DATA_HOME = opts.data or sealed_data(),
		XDG_STATE_HOME = opts.state or vim.fn.tempname(),
		XDG_CACHE_HOME = vim.fn.tempname(), -- (plugins keep small state there, e.g. barbar's closed buffers)
		NVIM_APPNAME = vim.fs.basename(config),
	}
	-- No real screen: a Neovim can't be the screen of another one, and a terminal emulator wouldn't work on every
	-- system. A screen's only effect on loading is the UIEnter event right after start-up (lazy.nvim fires VeryLazy and
	-- measures the startup time there), so the test sends UIEnter at that moment, then marks "ready" 1.5 s after
	-- VeryLazy (plugins loaded on VeryLazy have run by then).
	local hook = "lua vim.api.nvim_create_autocmd('VimEnter', { once = true, callback = function()"
		.. " vim.schedule(function() vim.api.nvim_exec_autocmds('UIEnter', {}) end) end })"
		.. " vim.api.nvim_create_autocmd('User', { pattern = 'VeryLazy', once = true, callback = function()"
		.. " vim.defer_fn(function() vim.fn.writefile({}, vim.env.STARTUP_TEST_READY) end, 1500) end })"
	local cmd = vim.list_extend({ vim.v.progpath, "--headless", "--embed", "--cmd", hook }, args)
	local chan = vim.fn.jobstart(cmd, { rpc = true, env = env, cwd = opts.cwd or config })
	watchdog.track(vim.fn.jobpid(chan))
	-- A file, not a question over RPC: a Neovim stuck at start-up never answers, and the test would hang with it.
	local ready = vim.wait(60000, function()
		return vim.uv.fs_stat(ready_file) ~= nil
	end, 100)
	if not ready then
		watchdog.kill(watchdog.family(vim.fn.jobpid(chan)))
		vim.fn.jobstop(chan)
		return nil
	end
	for _, step in ipairs(opts.steps or {}) do
		vim.rpcrequest(chan, "nvim_exec_lua", step, {})
		vim.wait(1500)
	end
	local result = vim.rpcrequest(chan, "nvim_exec_lua", PROBE, {})
	local family = watchdog.family(vim.fn.jobpid(chan)) -- (a plugin's download can outlive its Neovim)
	pcall(vim.rpcrequest, chan, "nvim_command", "qa!")
	vim.fn.jobwait({ chan }, 5000)
	watchdog.kill(family)
	return result
end

local function check_not_loaded(label, result, names)
	for _, name in ipairs(names) do
		if result.loaded[name] then
			fail(label .. ": " .. name .. " loaded at startup (" .. result.loaded[name] .. ")")
		end
	end
end

local function check_file_plugins(label, result, file)
	local missing = {}
	for _, key in ipairs({ "gitsigns", "ibl", "ufo", "illuminate", "todo" }) do
		if not result[key] then
			missing[#missing + 1] = key
		end
	end
	if result.file ~= file then
		fail(("%s: expected %s in the window, got %s"):format(label, file, result.file))
	elseif #missing > 0 or result.foldlevel ~= 99 then
		fail(("%s: not working: %s (foldlevel %s)"):format(label, table.concat(missing, ", "), result.foldlevel))
	else
		say(("ok   %-34s file plugins work (%.0f ms, %d plugins)"):format(label, result.ms, vim.tbl_count(result.loaded)))
	end
end

say(("Neovim %s, config %s"):format(tostring(vim.version()), config))

-- A file of this config with a TODO, inside git (for git signs).
local FILE = "lua/alexander/plugins/telescope/init.lua"
local file_name = vim.fs.basename(FILE)

-- 1. What loads at startup.
for _, case in ipairs({
	{ "start screen (nvim)", {} },
	{ "folder (nvim .)", { "." } },
}) do
	local r = start(case[2])
	if not r then
		fail(case[1] .. ": Neovim didn't finish starting")
	else
		local before = failures
		check_not_loaded(case[1], r, FILE_PLUGINS)
		check_not_loaded(case[1], r, ON_USE)
		check_not_loaded(case[1], r, { "trouble.nvim" })
		say(
			("%s %-34s %.0f ms, %d plugins loaded"):format(
				failures == before and "ok  " or "    ",
				case[1],
				r.ms,
				vim.tbl_count(r.loaded)
			)
		)
	end
end

-- 2. The file plugins work, however the file was opened.
local r = start({ FILE })
if not r then
	fail("nvim <file>: Neovim didn't finish starting")
else
	check_not_loaded("nvim <file>", r, ON_USE)
	check_file_plugins("nvim <file>", r, file_name)
end
r = start({}, { steps = { ("vim.cmd.edit(%q)"):format(FILE) } })
if not r then
	fail("opened from the start screen: Neovim didn't finish starting")
else
	check_file_plugins("opened from the start screen", r, file_name)
end
-- Open the file from the start screen and save the session (auto-session saves on quit in a terminal; a quit sent by
-- this test doesn't trigger that, so it saves explicitly), then start again: the session is restored.
local state, data = vim.fn.tempname(), sealed_data()
start({}, {
	state = state,
	data = data,
	steps = { ("vim.cmd.edit(%q)"):format(FILE), "vim.cmd('AutoSession save')" },
})
r = start({}, { state = state, data = data })
if not r then
	fail("restored session: Neovim didn't finish starting")
else
	check_file_plugins("restored session", r, file_name)
end

remove_links()
say(failures == 0 and "ALL PASSED" or (failures .. " FAILURE(S)"))
os.exit(failures)
