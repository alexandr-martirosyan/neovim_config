-- Watchdog for every test program in .github: a test process never outlives the process that started it, and never
-- runs past its time limit. When either happens it stops the processes it started and ends itself, so no test
-- keeps a computer busy after a test hangs, a session ends or its caller is killed. No one has to clean up afterwards.
--
--   local watchdog = dofile(<path to this file>)
--   watchdog.start(<max seconds>)       -- right at the start of the test program
--   watchdog.track(pid)                 -- each process the test starts (vim.system(...).pid, vim.fn.jobpid(job))
--   watchdog.check()                    -- call often from a debug hook that is already set (run.lua --coverage)
--   watchdog.family(pid)                -- every process started by `pid`, and by those, and so on
--
-- When the test ends (also normally), everything its Neovim started and left running is stopped too: a plugin's own
-- download (Copilot's server, started with curl) once kept running after the test.
--
-- Two guards: a timer once a second (runs while Neovim waits: vim.wait, vim.system():wait(), rpcrequest) and a debug
-- hook every 100000 Lua instructions (runs inside endless Lua loops, e.g. a deliberate mistake of the break test;
-- LuaJIT's compiler skips hooks, so it is switched off). Parent check: on macOS/Linux an orphan gets a new parent id;
-- on Windows the old parent id stops existing (kill(pid, 0) fails).
local M = {}

local deadline, parent, started, stopping = nil, nil, false, false
local children = {}

local function parent_alive()
	return vim.uv.os_getppid() == parent and vim.uv.kill(parent, 0) == 0
end

---All processes started by `pid`, directly or by one of those (not `pid` itself). Not inside a timer callback.
function M.family(pid)
	local found = {}
	for _, child in ipairs(vim.api.nvim_get_proc_children(pid)) do
		found[#found + 1] = child
		vim.list_extend(found, M.family(child))
	end
	return found
end

---Stop these processes.
function M.kill(pids)
	for _, pid in ipairs(pids) do
		pcall(vim.uv.kill, pid, "sigkill")
	end
end

local function kill_started()
	M.kill(M.family(vim.uv.os_getpid()))
	M.kill(vim.tbl_keys(children))
end

local function stop(reason)
	if vim.in_fast_event() then
		-- A timer callback may not list processes: the main loop does it. If the loop is stuck, the debug hook (below)
		-- gets there first, or the next timer tick ends this process without the list.
		if not stopping then
			stopping = true
			vim.schedule(function()
				stop(reason)
			end)
			return
		end
		M.kill(vim.tbl_keys(children))
	else
		kill_started()
	end
	io.stdout:write("\nwatchdog: " .. reason .. "; stopped this test and the processes it started\n")
	io.stdout:flush()
	-- End the process directly. os.exit is not enough: in a timer callback Neovim refuses it, and inside a scheduled
	-- callback during a wait it returns without exiting (an orphan kept looping at 100% CPU that way).
	vim.uv.kill(vim.uv.os_getpid(), "sigkill")
end

---Stop if the parent is gone or the time is up.
function M.check()
	if not started then
		return
	end
	if vim.uv.hrtime() > deadline then
		stop("time limit reached")
	elseif not parent_alive() then
		stop("the process that started this test is gone")
	end
end

---Start guarding this process: at most `max_seconds`, and only while its parent runs.
function M.start(max_seconds)
	if started then
		return
	end
	started = true
	parent = vim.uv.os_getppid()
	deadline = vim.uv.hrtime() + max_seconds * 1e9
	vim.api.nvim_create_autocmd("VimLeavePre", { callback = kill_started })
	local timer = assert(vim.uv.new_timer())
	timer:start(1000, 1000, M.check)
	timer:unref() -- the timer alone doesn't keep Neovim running
	jit.off()
	local last = 0
	if not debug.gethook() then
		debug.sethook(function()
			local now = vim.uv.hrtime()
			if now - last > 1e9 then -- check at most once a second
				last = now
				M.check()
			end
		end, "", 100000)
	end
end

---Remember a process this test started (it is stopped with the test).
function M.track(pid)
	if type(pid) == "number" and pid > 0 then
		children[pid] = true
	end
	return pid
end

---Forget a process that has ended.
function M.untrack(pid)
	children[pid] = nil
end

return M
