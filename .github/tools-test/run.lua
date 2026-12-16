-- Tool installer test on a fresh machine: install every tool, start each one by name (the way language servers are
-- started), start two language servers for real. Exits with the number of failures.
-- Never outlive the caller, at most 40 minutes (installs every tool) (.github/watchdog.lua).
dofile(
	vim.fs.joinpath(
		vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))),
		"watchdog.lua"
	)
).start(2400)
local T = require("alexander.tools")
local failures = 0
local function say(s)
	io.stdout:write(s, "\n")
end
local function fail(s)
	failures = failures + 1
	say("FAIL " .. s)
end

say(("System: %s %s"):format(T.platform()))
local done = false
---@diagnostic disable-next-line: duplicate-set-field
vim.notify = function(msg)
	say("notify: " .. tostring(msg):gsub("\n", " | "))
	if tostring(msg):match("^Install:") or tostring(msg):match("^All tools already") then
		done = true
	end
end
T.install()
if not vim.wait(1200000, function()
	return done
end, 500) then
	fail("install did not finish in 20 minutes")
end

-- 1. Every installed tool starts by name (no hang).
for _, tool in ipairs(T.list) do
	local st = T.status(tool)
	if st.own and #tool.bins == 0 then
		say(("ok   %-27s %-12s module (no program to start)"):format(tool.name, st.own.version))
	elseif st.own then
		local ok, res = pcall(function()
			return vim.system({ tool.bins[1], "--version" }, { text = true, timeout = 20000 }):wait()
		end)
		if not ok then
			fail(("%s: could not start by name: %s"):format(tool.name, tostring(res)))
		elseif res.signal and res.signal ~= 0 or res.code == 124 then
			fail(("%s: hung (killed after 20 s)"):format(tool.name))
		else
			local out = vim.trim((res.stdout or "") .. (res.stderr or "")):gsub("\n.*", ""):sub(1, 60)
			say(("ok   %-27s %-12s started by name (exit %d) %s"):format(tool.name, st.own.version, res.code, out))
		end
	else
		say(("skip %-27s not installed here"):format(tool.name))
	end
end

-- 2. Two language servers really start and initialize (a native one and an npm one).
local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
local function lsp_test(name, cmd, file, text)
	local path = vim.fs.joinpath(tmp, file)
	vim.fn.writefile({ text }, path)
	vim.cmd("edit " .. vim.fn.fnameescape(path))
	local init_error
	local id = vim.lsp.start({
		name = name,
		cmd = cmd,
		root_dir = tmp,
		on_error = function(_, err)
			init_error = tostring(err)
		end,
	})
	local client = id and vim.lsp.get_client_by_id(id)
	if not client then
		return fail(name .. ": did not start")
	end
	if vim.wait(60000, function()
		return client.initialized
	end, 200) then
		say(("ok   %s initialized (%s)"):format(name, cmd[1]))
	else
		fail(
			name
				.. ": did not initialize within 60 s"
				.. (init_error and (": " .. init_error:gsub("\n", " "):sub(1, 300)) or "")
		)
	end
	client:stop(true)
end
lsp_test("lua_ls", { "lua-language-server" }, "a.lua", "local x = 1")
lsp_test("tsc", { "tsc", "--lsp", "--stdio" }, "a.ts", "const x: number = 1")

say(failures == 0 and "ALL PASSED" or (failures .. " FAILURE(S)"))
vim.cmd("cquit " .. failures)
