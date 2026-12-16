-- .github/watchdog.lua: a test leaves no process behind, however it ends.
local watchdog = vim.fs.joinpath(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h"), "watchdog.lua")
local sleeper = vim.fn.has("win32") == 1 and { "ping", "-n", "60", "127.0.0.1" } or { "sleep", "60" }

-- Run a Neovim that starts a detached program (like a plugin's download), writes its id to a file, then runs `ending`.
-- Returns whether that program still runs afterwards.
local function left_running(ending)
	local dir = T.tmpdir()
	local script, pid_file = dir .. "/test.lua", dir .. "/pid"
	vim.fn.writefile(
		vim.split(
			([[
local watchdog = dofile(%q)
watchdog.start(%s)
local proc = vim.system(%s, { detach = true })
vim.fn.writefile({ tostring(proc.pid) }, %q)
%s]]):format(watchdog, ending.seconds or 60, vim.inspect(sleeper), pid_file, ending.code),
			"\n"
		),
		script
	)
	vim
		.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-n", "-l", script }, { timeout = 30000 })
		:wait()
	local pid = assert(tonumber(vim.fn.readfile(pid_file)[1]))
	local gone = vim.wait(3000, function()
		return vim.uv.kill(pid, 0) ~= 0
	end, 50)
	if not gone then
		vim.uv.kill(pid, "sigkill")
	end
	return not gone
end

describe("watchdog", function()
	it("stops what a test left running when the test ends normally", function()
		T.eq(left_running({ code = "" }), false)
	end)

	it("stops it when the time limit is reached while waiting", function()
		T.eq(left_running({ seconds = 1, code = "vim.wait(20000)" }), false)
	end)

	it("stops it when the time limit is reached in an endless loop", function()
		T.eq(left_running({ seconds = 1, code = "while true do end" }), false)
	end)
end)
