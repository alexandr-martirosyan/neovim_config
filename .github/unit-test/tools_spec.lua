-- The tool installer (lua/alexander/tools): a temporary tools folder (NVIM_TOOLS_DIR), programs (npm, uv, curl, tar)
-- replaced by fakes, so nothing is downloaded or installed. The real downloads are tested by .github/tools-test.
local P = "alexander.tools"

-- Fresh installer modules in a temporary tools folder.
local function setup()
	local dir = T.tmpdir()
	T.env("NVIM_TOOLS_DIR", dir)
	T.fresh(P)
	local util = require(P .. ".util")
	return util, dir
end

-- Replace util.run: `handler(args, opts)` returns the program's result ({ code, stdout, stderr }; default: success).
-- The callback runs on the main loop, as with real programs.
local function fake_run(util, handler)
	local calls = {}
	T.stub(util, "run", function(args, opts, cb)
		calls[#calls + 1] = { args = args, opts = opts }
		local res = (handler and handler(args, opts)) or {}
		res.code, res.stdout, res.stderr = res.code or 0, res.stdout or "", res.stderr or ""
		vim.schedule(function()
			cb(res)
		end)
	end)
	return calls
end

-- Run an installer function that ends with a vim.notify; returns the messages once `count` have arrived.
local function notified(fn, count)
	local notes = T.notifications()
	fn()
	T.wait(function()
		return #notes >= (count or 1)
	end)
	return notes
end

local function value_after(args, flag)
	for i, a in ipairs(args) do
		if a == flag then
			return args[i + 1]
		end
	end
end

local function exe(dir, name)
	-- an executable program file the way this system finds it
	local util = require(P .. ".util")
	local path = vim.fs.joinpath(dir, name .. (util.is_win and ".cmd" or ""))
	T.write(path, util.is_win and "@echo off\r\n" or "#!/bin/sh\n")
	if not util.is_win then
		vim.uv.fs_chmod(path, 493)
	end
	return path
end

describe("tools util", function()
	it("keeps everything in the tools folder", function()
		local util, dir = setup()
		T.eq(util.root, dir)
		T.eq(util.bin, vim.fs.joinpath(dir, "bin"))
		T.eq(util.pkg_dir({ name = "x" }), vim.fs.joinpath(dir, "packages", "x"))
		T.eq(util.log_file, vim.fs.joinpath(dir, "tools.log"))
		T.eq(util.mason_bin, vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin"))
		T.eq(util.path_sep, util.is_win and ";" or ":")
	end)

	it("uses Neovim's data folder unless NVIM_TOOLS_DIR says otherwise", function()
		T.env("NVIM_TOOLS_DIR", nil)
		T.fresh(P)
		T.eq(require(P .. ".util").root, vim.fs.joinpath(vim.fn.stdpath("data"), "tools"))
	end)

	it("logs with a time stamp and sends titled messages", function()
		local util = setup()
		util.log("first")
		util.log("second")
		local log = T.read(util.log_file)
		T.has(log, "^%[%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d%] first\n%[", true)
		local notes = {}
		T.stub(vim, "notify", function(msg, level, opts)
			notes[#notes + 1] = { msg, level, opts.title }
		end)
		util.notify("hi")
		util.notify("bad", vim.log.levels.WARN)
		T.eq(#notes, 0) -- scheduled: allowed from callbacks
		T.wait(function()
			return #notes == 2
		end)
		T.eq(notes, { { "hi", vim.log.levels.INFO, "Tools" }, { "bad", vim.log.levels.WARN, "Tools" } })
	end)

	it("runs programs without blocking and logs their output", function()
		local util = setup()
		local res
		local cmd = {
			vim.v.progpath,
			"--clean",
			"--headless",
			"-c",
			"lua io.stdout:write('OUT' .. 'PUT' .. vim.env.TOOLS_TEST_VAR) io.stderr:write('ERR' .. 'OR') os.exit(3)",
			"-c", -- (if the line above fails, e.g. the variable is missing, this ends it instead of leaving it open)
			"cquit 4",
		}
		util.run(cmd, { env = { TOOLS_TEST_VAR = "-from-env" } }, function(r)
			res = r
		end)
		T.wait(function()
			return res ~= nil
		end, 20000)
		T.eq({ res.code, res.stdout }, { 3, "OUTPUT-from-env" }) -- settings (env) reach the program; text output
		local log = T.read(util.log_file)
		T.has(log, "] $ " .. table.concat(cmd, " ") .. "\n")
		T.has(log, "] OUTPUT-from-env\nERROR\n")
		-- (the command line logged includes the safety `-c cquit 4`)
		-- a program without output logs only its command line
		local before = #vim.split(T.read(util.log_file), "\n")
		res = nil
		util.run({ vim.v.progpath, "--clean", "--headless", "-c", "qa!" }, {}, function(r)
			res = r
		end)
		T.wait(function()
			return res ~= nil
		end, 20000)
		T.eq(#vim.split(T.read(util.log_file), "\n"), before + 1)
		-- a program that can't be started
		util.run({ "no-such-program-xyz" }, {}, function(r)
			res = r
		end)
		T.wait(function()
			return res.code == -1
		end)
		T.has(T.read(util.log_file), "failed to start")
	end)

	it("starts npm through cmd.exe on Windows", function()
		local util = setup()
		local seen
		T.stub(vim, "system", function(args)
			seen = args
			error("stop here")
		end)
		T.stub(util, "is_win", true)
		util.run({ "npm", "view", "x" }, {}, function() end)
		T.eq(seen, { "cmd.exe", "/c", "npm", "view", "x" })
		util.run({ "curl", "x" }, {}, function() end)
		T.eq(seen, { "curl", "x" })
		util.is_win = false
		util.run({ "npm", "x" }, {}, function() end)
		T.eq(seen, { "npm", "x" })
	end)

	it("shortens program output to the last meaningful line", function()
		local util = setup()
		T.eq(util.first_line({ stderr = "warning\nerror: broke\n  \n", stdout = "x" }), "error: broke")
		T.eq(util.first_line({ stderr = "", stdout = "only out" }), "only out")
		T.eq(util.first_line({ stderr = "", stdout = nil }), "")
		T.eq(#util.first_line({ stderr = ("a"):rep(500) }), 200)
		T.eq(util.first_line({ stderr = "---\n" }), "---")
	end)

	it("swaps a finished copy in, keeping the old one when that fails", function()
		local util, dir = setup()
		local target, new = dir .. "/pkg", dir .. "/pkg.new"
		-- first install: nothing to replace
		T.write(new .. "/v", "1")
		T.eq({ util.swap_in(new, target) }, { true })
		T.eq(T.read(target .. "/v"), "1")
		T.eq(vim.uv.fs_stat(new), nil)
		-- update
		T.write(new .. "/v", "2")
		T.write(target .. ".old/leftover", "x") -- from an earlier interrupted update
		T.eq({ util.swap_in(new, target) }, { true })
		T.eq(T.read(target .. "/v"), "2")
		T.eq(vim.uv.fs_stat(target .. ".old"), nil)
		-- the current copy can't be moved (Windows: a program in it is running)
		T.write(new .. "/v", "3")
		local rename = vim.uv.fs_rename
		T.stub(vim.uv, "fs_rename", function(from, to)
			if from == target then
				return nil, "EBUSY: resource busy"
			end
			return rename(from, to)
		end)
		local ok, err = util.swap_in(new, target)
		T.eq(ok, false)
		T.has(err, "is it running?")
		T.has(err, "EBUSY")
		T.eq(T.read(target .. "/v"), "2")
		T.eq(vim.uv.fs_stat(new), nil)
		-- the new copy can't be moved into place: the old one is put back
		T.write(new .. "/v", "4")
		vim.uv.fs_rename = function(from, to)
			if from == new then
				return nil, "EACCES"
			end
			return rename(from, to)
		end
		ok, err = util.swap_in(new, target)
		T.eq(ok, false)
		T.has(err, "can't move the new copy into place: EACCES")
		T.eq(T.read(target .. "/v"), "2")
		T.eq(vim.uv.fs_stat(new), nil)
	end)

	it("reads and writes JSON through the shared helper", function()
		local util, dir = setup()
		util.write_json(dir .. "/r.json", { version = "1" })
		T.eq(util.read_json(dir .. "/r.json"), { version = "1" })
		T.eq(util.read_json(dir .. "/missing.json"), nil)
		T.write(dir .. "/bad.json", "{")
		T.eq(util.read_json(dir .. "/bad.json"), nil)
		T.write(dir .. "/num.json", "5")
		T.eq(util.read_json(dir .. "/num.json"), nil)
	end)
end)

describe("tools platform", function()
	local function uname(sysname, machine)
		T.stub(vim.uv, "os_uname", function()
			return { sysname = sysname, machine = machine }
		end)
	end

	it("names the system and processor", function()
		setup()
		local platform = require(P .. ".platform")
		uname("Darwin", "arm64")
		T.eq({ platform.platform() }, { "darwin", "arm64" })
		uname("Windows_NT", "AMD64")
		T.eq({ platform.platform() }, { "win", "x64" })
		uname("Linux", "x86_64")
		T.stub(vim.fn, "glob", function()
			return ""
		end)
		T.eq({ platform.platform() }, { "linux", "x64", "gnu" })
		uname("Linux", "aarch64")
		vim.fn.glob = function(pattern)
			return pattern == "/lib/ld-musl-*" and "/lib/ld-musl-aarch64.so.1" or ""
		end
		T.eq({ platform.platform() }, { "linux", "arm64", "musl" })
		uname("Linux", "riscv64")
		T.eq(select(2, platform.platform()), "riscv64")
		uname("FreeBSD", "x64")
		T.eq({ platform.platform() }, { "linux", "x64", "musl" })
	end)

	it("lists download names to try, most specific first", function()
		setup()
		local platform = require(P .. ".platform")
		local function on(os_name, arch, libc, rosetta)
			T.stub(platform, "platform", function()
				return os_name, arch, libc
			end)
			T.stub(platform, "rosetta", function()
				return rosetta
			end)
			return platform.keys()
		end
		T.eq(on("linux", "x64", "gnu"), { "linux_x64_gnu", "linux_x64" })
		T.eq(on("win", "arm64"), { "win_arm64", "win_x64" }) -- Windows on ARM runs Intel programs
		T.eq(on("darwin", "arm64", nil, true), { "darwin_arm64", "darwin_x64" }) -- with Rosetta 2
		T.eq(on("darwin", "arm64", nil, false), { "darwin_arm64" })
		T.eq(on("darwin", "x64"), { "darwin_x64" })
		T.eq(on("linux", "arm64", "gnu"), { "linux_arm64_gnu", "linux_arm64" })
	end)

	it("detects Rosetta 2", function()
		setup()
		local platform = require(P .. ".platform")
		T.stub(vim.uv, "fs_stat", function(p)
			return p:find("libRosettaRuntime", 1, true) and {} or nil
		end)
		T.ok(platform.rosetta())
		vim.uv.fs_stat = function() end
		T.ok(not platform.rosetta())
	end)

	it("finds programs in a search path, not folders", function()
		local util, dir = setup()
		local platform = require(P .. ".platform")
		local a, b = dir .. "/a", dir .. "/b"
		vim.fn.mkdir(a .. "/tool" .. (util.is_win and ".cmd" or ""), "p") -- a folder with the program's name
		local found = exe(b, "tool")
		T.eq(platform.find_in(table.concat({ "", a, b }, util.path_sep), "tool"), found)
		T.eq(platform.find_in(a, "tool"), nil)
		T.eq(platform.find_in(dir .. "/empty", "tool"), nil)
		T.eq(platform.find_in(nil, "tool"), nil)
	end)

	it("tries the Windows program endings", function()
		local util, dir = setup()
		local platform = require(P .. ".platform")
		local tried = {}
		T.stub(util, "is_win", true)
		T.stub(vim.fn, "executable", function(p)
			tried[#tried + 1] = vim.fs.basename(p)
			return 0
		end)
		platform.find_in(dir, "rg")
		T.eq(tried, { "rg.exe", "rg.cmd", "rg.bat", "rg" })
	end)

	it("says how to install helper programs on each system", function()
		setup()
		local platform = require(P .. ".platform")
		local os_name = "darwin"
		T.stub(platform, "platform", function()
			return os_name
		end)
		T.has(platform.hint("npm"), "brew install node")
		T.eq(platform.hint("unzip"), "install unzip") -- macOS has no entry: generic text
		T.eq(platform.hint("other"), "install other")
		T.eq(platform.prerequisites(), { "curl", "tar", "npm", "uv", "gzip" })
		os_name = "linux"
		T.has(platform.hint("unzip"), "apt install unzip")
		T.eq(platform.prerequisites(), { "curl", "tar", "npm", "uv", "unzip", "gzip" })
		os_name = "win"
		T.has(platform.hint("npm"), "winget")
		T.eq(platform.prerequisites(), { "curl", "tar", "npm", "uv" })
	end)

	it("lists the helper programs that are missing", function()
		setup()
		local platform = require(P .. ".platform")
		T.eq(platform.missing({ "no-such-program-xyz" }), { "no-such-program-xyz" })
		T.eq(platform.missing({ vim.fn.fnamemodify(vim.v.progpath, ":t:r") }), {})
	end)
end)

describe("tools launchers", function()
	it("writes a start script for each program and removes them", function()
		local util, dir = setup()
		local launchers = require(P .. ".launchers")
		local tool = { name = "it's", bins = { "a", "b" } }
		T.stub(util, "is_win", false)
		launchers.link(tool, { bins = { a = "bin/a", b = "x/b" } })
		local script = T.read(dir .. "/bin/a")
		local target = vim.fs.joinpath(util.pkg_dir(tool), "bin/a")
		T.eq(script, "#!/bin/sh\nexec '" .. target:gsub("'", "'\\''") .. '\' "$@"\n')
		if vim.fn.has("win32") == 0 then
			T.eq(vim.uv.fs_stat(dir .. "/bin/a").mode % 512, 493) -- 0755
		end
		T.ok(vim.uv.fs_stat(dir .. "/bin/b"))
		launchers.remove(tool)
		T.eq(vim.uv.fs_stat(dir .. "/bin/a"), nil)
		-- Windows: <name>.cmd with backslashes
		util.is_win = true
		launchers.link(tool, { bins = { a = "bin/a.exe" } })
		T.eq(
			T.read(dir .. "/bin/a.cmd"),
			'@call "' .. vim.fs.joinpath(util.pkg_dir(tool), "bin/a.exe"):gsub("/", "\\") .. '" %*\r\n'
		)
		launchers.remove(tool)
		T.eq(vim.uv.fs_stat(dir .. "/bin/a.cmd"), nil)
	end)

	it("sets the recipe's environment variables for this system only", function()
		local util, dir = setup()
		local launchers = require(P .. ".launchers")
		local os_name = "linux"
		T.stub(require(P .. ".platform"), "platform", function()
			return os_name, "arm64"
		end)
		local tool = { name = "t", bins = { "a" }, env = { linux = { B = "2", A = "1" }, win = { C = "3" } } }
		local target = vim.fs.joinpath(util.pkg_dir(tool), "a")
		T.stub(util, "is_win", false)
		launchers.link(tool, { bins = { a = "a" } })
		T.eq(T.read(dir .. "/bin/a"), "#!/bin/sh\nexport A='1'\nexport B='2'\nexec '" .. target .. '\' "$@"\n')
		os_name = "darwin"
		launchers.link(tool, { bins = { a = "a" } })
		T.eq(T.read(dir .. "/bin/a"), "#!/bin/sh\nexec '" .. target .. '\' "$@"\n')
		os_name, util.is_win = "win", true
		launchers.link(tool, { bins = { a = "a" } })
		T.eq(T.read(dir .. "/bin/a.cmd"), '@set "C=3"\r\n@call "' .. target:gsub("/", "\\") .. '" %*\r\n')
	end)

	it("starts PowerShell on Linux without the system package libicu", function()
		setup()
		for _, tool in ipairs(require(P .. ".list")) do
			if tool.name == "pwsh" then
				T.eq(tool.env, { linux = { DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = "1" } })
				return
			end
		end
		error("no pwsh recipe")
	end)
end)

describe("tools status", function()
	local function tool(extra)
		return vim.tbl_extend("force", { name = "t", bins = { "tprog" }, npm = { "t" } }, extra or {})
	end

	it("finds our copy, Mason's and the system's, and which one Neovim uses", function()
		local util, dir = setup()
		local status = require(P .. ".status")
		local sys = T.tmpdir()
		T.stub(util, "system_path", sys)
		T.stub(util, "mason_bin", dir .. "/mason/bin")
		T.stub(util, "mason_root", dir .. "/mason")
		local t = tool({ mason = "t-mason" })
		T.eq(status.status(t), { active = nil })
		exe(sys, "tprog")
		local st = status.status(t)
		T.eq(st.active, "system")
		T.ok(st.system)
		exe(dir .. "/mason/bin", "tprog")
		T.write(dir .. "/mason/packages/t-mason/mason-receipt.json", '{"source":{"id":"pkg:npm/t@2.0.1"}}')
		st = status.status(t)
		T.eq({ st.active, st.mason.version }, { "Mason", "2.0.1" })
		-- a receipt without our start script doesn't count
		util.write_json(vim.fn.mkdir(util.pkg_dir(t), "p") and vim.fs.joinpath(util.pkg_dir(t), "receipt.json"), {
			source = "npm",
			version = "3",
			bins = {},
		})
		T.eq(status.status(t).active, "Mason")
		exe(util.bin, "tprog")
		st = status.status(t)
		T.eq({ st.active, st.own.version }, { "ours", "3" })
		T.eq(status.receipt(t).source, "npm")
		T.eq(status.copies(st), { "ours 3 (npm)", "Mason 2.0.1", "system " .. vim.fn.fnamemodify(st.system, ":~") })
		-- a system copy in the home folder is shown with ~
		T.eq(status.copies({ system = vim.fs.joinpath(vim.env.HOME, "bin", "x") }), { "system ~/bin/x" })
		-- a Mason package without a readable version, and a tool without a Mason name
		T.write(dir .. "/mason/packages/t-mason/mason-receipt.json", "{}")
		T.eq(status.copies(status.status(t))[2], "Mason")
		T.eq(status.status(tool()).mason.version, nil)
	end)

	it("ignores a system copy that doesn't run when the recipe asks to check it", function()
		local util = setup()
		local status = require(P .. ".status")
		local sys = T.tmpdir()
		T.stub(util, "system_path", sys)
		T.stub(util, "mason_bin", T.tmpdir())
		local prog = exe(sys, "tprog")
		local runs = 0
		T.stub(vim, "system", function(args)
			runs = runs + 1
			T.eq(args, { prog, "--version" })
			return {
				wait = function()
					return { code = 1 }
				end,
			}
		end)
		local st = status.status(tool({ verify = true }))
		T.eq({ st.active, st.broken }, { nil, prog })
		-- a copy that runs counts (checked once)
		local ok_prog = exe(T.tmpdir(), "tok")
		util.system_path = vim.fs.dirname(ok_prog)
		vim.system = function()
			return {
				wait = function()
					return { code = 0 }
				end,
			}
		end
		T.eq(status.status({ name = "tok", bins = { "tok" }, npm = { "x" }, verify = true }).active, "system")
		util.system_path = sys
		status.status(tool({ verify = true }))
		T.eq(runs, 1) -- remembered for the session
		T.eq(status.status(tool()).active, "system") -- no check asked
	end)

	it("counts a module (no program) as ours when its files are installed", function()
		local util = setup()
		local status = require(P .. ".status")
		local mod = { name = "mod", bins = {}, github = { repo = "o/r", assets = { any = { file = "m.zip", bin = "m" } } } }
		T.eq(status.status(mod), { active = nil })
		vim.fn.mkdir(util.pkg_dir(mod), "p")
		util.write_json(
			vim.fs.joinpath(util.pkg_dir(mod), "receipt.json"),
			{ source = "github", version = "v1", bins = {} }
		)
		local st = status.status(mod)
		T.eq({ st.active, st.own.version, st.mason, st.system }, { "ours", "v1", nil, nil })
		T.eq(status.copies(st), { "ours v1 (github)" })
	end)

	it("knows whether a source has anything for this system", function()
		setup()
		local status = require(P .. ".status")
		T.ok(status.available(tool()))
		T.ok(not status.available({ name = "g", bins = { "g" }, github = { repo = "o/r", assets = {} } }))
	end)
end)

describe("tools sources", function()
	it("picks the source from the recipe", function()
		setup()
		local sources = require(P .. ".sources")
		T.eq(sources.for_tool({ npm = { "x" } }).name, "npm")
		T.eq(sources.for_tool({ pypi = "x" }).name, "pypi")
		T.eq(sources.for_tool({ github = {} }).name, "github")
		local ok, err = pcall(sources.for_tool, { name = "nosource" })
		T.ok(not ok)
		T.has(err, "recipe 'nosource' has no source")
	end)

	it("npm: newest version, install into a fresh folder, swap in", function()
		local util = setup()
		local npm = require(P .. ".sources.npm")
		local t = { name = "ls", bins = { "ls-bin", "other" }, npm = { "pkg-a", "pkg-b" } }
		T.eq(npm.needs(t), { "npm" })
		T.ok(npm.available(t))
		local fail = false
		local calls = fake_run(util, function(args)
			if args[2] == "view" then
				return fail and { code = 1, stderr = "E404 not found" } or { stdout = "4.5.6\n" }
			end
			if fail then
				return { code = 1, stderr = "npm ERR! network" }
			end
			local prefix = value_after(args, "--prefix")
			T.write(prefix .. "/node_modules/pkg-a/package.json", '{"version":"4.5.6"}')
		end)
		local got
		npm.latest(t, function(v, err)
			got = { v, err }
		end)
		T.wait(function()
			return got
		end)
		T.eq(got, { "4.5.6" })
		T.eq(calls[1].args, { "npm", "view", "pkg-a", "version" })
		got = nil
		npm.install(t, function(err, result)
			got = { err, result }
		end)
		T.wait(function()
			return got
		end)
		T.eq(got[1], nil)
		T.eq(got[2].version, "4.5.6")
		T.eq(got[2].bins, {
			["ls-bin"] = "node_modules/.bin/ls-bin" .. (util.is_win and ".cmd" or ""),
			other = "node_modules/.bin/other" .. (util.is_win and ".cmd" or ""),
		})
		T.eq(calls[2].args, {
			"npm",
			"install",
			"--prefix",
			util.pkg_dir(t) .. ".new",
			"--no-fund",
			"--no-audit",
			"--loglevel=error",
			"pkg-a@latest",
			"pkg-b@latest",
		})
		T.ok(vim.uv.fs_stat(util.pkg_dir(t) .. "/node_modules/pkg-a/package.json"))
		T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. ".new"), nil)
		-- failures keep the installed copy
		fail = true
		got = nil
		npm.latest(t, function(v, err)
			got = { v, err }
		end)
		T.wait(function()
			return got
		end)
		T.eq(got, { nil, "E404 not found" })
		got = nil
		npm.install(t, function(err)
			got = { err }
		end)
		T.wait(function()
			return got
		end)
		T.eq(got[1], "npm install failed: npm ERR! network")
		T.ok(vim.uv.fs_stat(util.pkg_dir(t) .. "/node_modules/pkg-a/package.json"))
		T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. ".new"), nil)
	end)

	it("npm: starts from an empty folder and names Windows start scripts .cmd", function()
		local util = setup()
		local npm = require(P .. ".sources.npm")
		local t = { name = "w", bins = { "wbin" }, npm = { "w" } }
		T.write(util.pkg_dir(t) .. ".new/stale-from-an-interrupted-install", "x")
		fake_run(util)
		T.stub(util, "is_win", true)
		local got
		npm.install(t, function(err, result)
			got = { err, result }
		end)
		T.wait(function()
			return got
		end)
		T.eq(got[2].bins, { wbin = "node_modules/.bin/wbin.cmd" })
		T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. "/stale-from-an-interrupted-install"), nil)
	end)

	it("npm: reports a copy that can't be replaced and an unknown version", function()
		local util = setup()
		local npm = require(P .. ".sources.npm")
		local t = { name = "x", bins = { "x" }, npm = { "x" } }
		fake_run(util)
		T.stub(util, "swap_in", function()
			return false, "can't replace"
		end)
		local got
		npm.install(t, function(err)
			got = err
		end)
		T.wait(function()
			return got
		end)
		T.eq(got, "can't replace")
		util.swap_in = function()
			return true
		end
		got = nil
		npm.install(t, function(err, result)
			got = { err, result }
		end)
		T.wait(function()
			return got
		end)
		T.eq(got[2].version, "?")
	end)

	it("pypi: installs exactly the newest release with a Python it supports", function()
		local util = setup()
		local pypi = require(P .. ".sources.pypi")
		local t = { name = "md", bins = { "md" }, pypi = "md" }
		T.eq(pypi.needs(t), { "uv" })
		T.ok(pypi.available(t))
		local page = '{"info":{"version":"0.1.10","requires_python":">=3.10"}}'
		local listing = "md-extra v9.9\n- md-extra\nxmd v8\nmd v0.1.10\n- md\n"
		local install_code = 0
		local calls = fake_run(util, function(args)
			if args[1] == "curl" then
				return { stdout = page, code = page == "" and 22 or 0, stderr = "404" }
			elseif args[3] == "list" then
				return { stdout = listing }
			elseif args[3] == "install" then
				return { code = install_code, stderr = "no solution" }
			end
		end)
		local got
		local function call(fn)
			got = nil
			fn(t, function(...)
				got = { ... }
			end)
			T.wait(function()
				return got
			end)
			return got
		end
		T.eq(call(pypi.latest), { "0.1.10" })
		T.eq(calls[1].args, { "curl", "-fsSL", "https://pypi.org/pypi/md/json" })
		local r = call(pypi.install)
		T.eq(r[1], nil)
		T.eq(r[2], { version = "0.1.10", bins = { md = "bin/md" .. (util.is_win and ".exe" or "") } })
		T.eq(calls[#calls].args, { "uv", "tool", "list" })
		T.eq(calls[#calls].opts.env.UV_TOOL_DIR, vim.fs.joinpath(util.root, "uv"))
		local install = calls[#calls - 1]
		T.eq(install.args, { "uv", "tool", "install", "--force", "--upgrade", "--python", ">=3.10", "md==0.1.10" })
		T.eq(install.opts.env, {
			UV_TOOL_DIR = vim.fs.joinpath(util.root, "uv"),
			UV_TOOL_BIN_DIR = vim.fs.joinpath(util.pkg_dir(t), "bin"),
		})
		-- no Python range on PyPI: no --python; PyPI unreachable: uv's own choice, version from `uv tool list`
		page = '{"info":{"version":"1.0","requires_python":""}}'
		call(pypi.install)
		T.eq(calls[#calls - 1].args, { "uv", "tool", "install", "--force", "--upgrade", "md==1.0" })
		page = ""
		T.eq(call(pypi.latest), { nil, "404" })
		r = call(pypi.install)
		T.eq(calls[#calls - 1].args, { "uv", "tool", "install", "--force", "--upgrade", "md" })
		T.eq(r[2].version, "0.1.10")
		listing = "other v1\n"
		T.eq(call(pypi.install)[2].version, "?")
		page = '{"info":{}}'
		T.eq(call(pypi.latest), { nil, "no release found on PyPI" })
		T.stub(util, "is_win", true)
		page = '{"info":{"version":"0.1.10"}}'
		listing = "md v0.1.10\n"
		T.eq(call(pypi.install)[2].bins, { md = "bin/md.exe" })
		util.is_win = false
		install_code = 2
		T.eq(call(pypi.install), { "uv tool install failed: no solution" })
		-- uninstall removes uv's environment too
		call(pypi.uninstall)
		T.eq(calls[#calls].args, { "uv", "tool", "uninstall", "md" })
	end)

	describe("github", function()
		local function gh(assets)
			return { name = "g", bins = { "gbin" }, github = { repo = "own/rep", assets = assets } }
		end
		local function on(platform_keys, os_name)
			local platform = require(P .. ".platform")
			T.stub(platform, "keys", function()
				return platform_keys
			end)
			T.stub(platform, "platform", function()
				return os_name or "darwin"
			end)
		end

		it("chooses this system's download and the helper programs it needs", function()
			setup()
			local github = require(P .. ".sources.github")
			local t = gh({
				darwin_x64 = { file = "g-{version}.tar.gz", bin = "g" },
				linux_x64 = { file = "g.zip", bin = "g" },
				win_x64 = { file = "g.exe.gz", bin = "g.exe" },
				linux_arm64 = { file = "g-plain", bin = "g" },
			})
			on({ "darwin_arm64", "darwin_x64" })
			T.ok(github.available(t))
			T.eq(github.needs(t), { "curl", "tar" })
			on({ "linux_x64_gnu", "linux_x64" }, "linux")
			T.eq(github.needs(t), { "curl", "unzip" })
			on({ "linux_x64" }, "darwin") -- (a .zip off Linux: bsdtar)
			T.eq(github.needs(t), { "curl", "tar" })
			on({ "win_x64" }, "win")
			T.eq(github.needs(t), { "curl", "gzip" })
			on({ "linux_arm64" }, "linux")
			T.eq(github.needs(t), { "curl" })
			on({ "win_arm64" }, "win")
			T.ok(not github.available(t))
			T.eq(github.needs(t), { "curl" })
			on({ "linux_x64" })
			T.eq(github.needs(gh({ linux_x64 = { file = "g.tgz", bin = "g" } })), { "curl", "tar" })
		end)

		it("finds the newest release from GitHub's redirect", function()
			local util = setup()
			local github = require(P .. ".sources.github")
			local answer = { stdout = "https://github.com/own/rep/releases/tag/v1.2.3\n" }
			local calls = fake_run(util, function()
				return answer
			end)
			local got
			github.latest(gh({}), function(tag, err)
				got = { tag, err }
			end)
			T.wait(function()
				return got
			end)
			T.eq(got, { "v1.2.3" })
			T.eq(calls[1].args, {
				"curl",
				"-sSIL",
				"-o",
				util.is_win and "NUL" or "/dev/null",
				"-w",
				"%{url_effective}",
				"https://github.com/own/rep/releases/latest",
			})
			T.stub(util, "is_win", true)
			got = nil
			github.latest(gh({}), function(tag)
				got = tag
			end)
			T.wait(function()
				return got
			end)
			T.eq(value_after(calls[2].args, "-o"), "NUL")
			util.is_win = false
			answer = { code = 6, stderr = "could not resolve host" }
			got = nil
			github.latest(gh({}), function(tag, err)
				got = { tag, err }
			end)
			T.wait(function()
				return got
			end)
			T.eq(got[1], nil)
			T.has(got[2], "no release found for own/rep (could not resolve host)")
		end)

		-- Fake curl / tar / unzip / gzip that create the files real ones would.
		local function fake_programs(util, opts)
			opts = opts or {}
			return fake_run(util, function(args)
				if args[1] == "curl" and args[2] == "-sSIL" then
					return { stdout = "https://github.com/own/rep/releases/tag/" .. (opts.tag or "v2.0.0") }
				elseif args[1] == "curl" then
					if opts.download_fails then
						return { code = 22, stderr = "404" }
					end
					T.write(value_after(args, "-o"), "archive")
				elseif opts.unpack_fails then
					return { code = 1, stderr = "corrupt" }
				elseif args[1] == "gzip" then
					local gz = args[3]
					T.write(gz:gsub("%.gz$", ""), "program")
					os.remove(gz)
				elseif args[1]:match("tar[%.exe]*$") then
					if not opts.empty then
						T.write(value_after(args, "-C") .. "/" .. (opts.inside or "g-2.0.0/g"), "program")
					end
				elseif args[1] == "unzip" then
					T.write(value_after(args, "-d") .. "/g", "program")
				end
			end)
		end

		local function install(github, t)
			local got
			github.install(t, function(err, result)
				got = { err, result }
			end)
			T.wait(function()
				return got
			end)
			return got
		end

		it("downloads, unpacks and swaps in a .tar.gz", function()
			local util = setup()
			T.stub(util, "is_win", false) -- (Windows' own tar: tested below)
			local github = require(P .. ".sources.github")
			on({ "darwin_arm64" })
			local calls = fake_programs(util)
			local t = gh({ darwin_arm64 = { file = "g-{version}-{v}.tar.gz", bin = "g-{v}/g" } })
			T.write(util.pkg_dir(t) .. "/old", "previous copy")
			local got = install(github, t)
			T.eq(got, { nil, { version = "v2.0.0", bins = { gbin = "g-2.0.0/g" } } })
			T.eq(T.read(util.pkg_dir(t) .. "/g-2.0.0/g"), "program")
			T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. "/old"), nil)
			T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. "/g-v2.0.0-2.0.0.tar.gz"), nil) -- the download is removed
			local download = util.pkg_dir(t) .. ".new/g-v2.0.0-2.0.0.tar.gz"
			T.eq(calls[2].args, {
				"curl",
				"-fL",
				"--retry",
				"2",
				"-o",
				download,
				"https://github.com/own/rep/releases/download/v2.0.0/g-v2.0.0-2.0.0.tar.gz",
			})
			T.eq(calls[3].args, { "tar", "-xzf", download, "-C", util.pkg_dir(t) .. ".new" })
			if vim.fn.has("win32") == 0 then
				T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. "/g-2.0.0/g").mode % 512, 493)
			end
		end)

		it("unpacks .zip with unzip on Linux and with tar elsewhere", function()
			local util = setup()
			local github = require(P .. ".sources.github")
			local t = gh({ linux_x64 = { file = "g.zip", bin = "g" } })
			on({ "linux_x64" }, "linux")
			local calls = fake_programs(util)
			T.eq(install(github, t)[1], nil)
			local tmp = util.pkg_dir(t) .. ".new"
			T.eq(calls[3].args, { "unzip", "-oq", tmp .. "/g.zip", "-d", tmp })
			on({ "linux_x64" }, "darwin")
			calls = fake_programs(util, { inside = "g" })
			T.eq(install(github, t)[1], nil)
			T.eq(calls[3].args[2], "-xf")
		end)

		it("unpacks a single .gz program and renames a plain download", function()
			local util = setup()
			local github = require(P .. ".sources.github")
			on({ "linux_x64" }, "linux")
			fake_programs(util)
			local t = gh({ linux_x64 = { file = "ra-linux.gz", bin = "rust-analyzer" } })
			T.write(util.pkg_dir(t) .. ".new/stale", "from an interrupted download")
			local calls = fake_programs(util)
			T.eq(install(github, t)[1], nil)
			T.eq(calls[3].args, { "gzip", "-df", util.pkg_dir(t) .. ".new/ra-linux.gz" })
			T.eq(vim.uv.fs_stat(util.pkg_dir(t) .. "/stale"), nil)
			T.eq(T.read(util.pkg_dir(t) .. "/rust-analyzer"), "program")
			local plain = gh({ linux_x64 = { file = "hadolint-linux", bin = "hadolint" } })
			T.eq(install(github, plain)[1], nil)
			T.eq(T.read(util.pkg_dir(plain) .. "/hadolint"), "archive")
			local same = gh({ linux_x64 = { file = "tool", bin = "tool" } })
			T.eq(install(github, same)[1], nil)
		end)

		it("uses Windows' own tar.exe, not another tar on the search path", function()
			local util = setup()
			local github = require(P .. ".sources.github")
			on({ "win_x64" }, "win")
			T.stub(util, "is_win", true)
			T.env("SystemRoot", "C:\\Windows")
			T.stub(vim.fn, "executable", function(p)
				return p == "C:\\Windows\\System32\\tar.exe" and 1 or 0
			end)
			local calls = fake_programs(util, { inside = "g.exe" })
			T.eq(install(github, gh({ win_x64 = { file = "g.zip", bin = "g.exe" } }))[1], nil)
			T.eq(calls[3].args[1], "C:\\Windows\\System32\\tar.exe")
			vim.env.SystemRoot = nil -- not set: the usual Windows folder
			calls = fake_programs(util, { inside = "g.exe" })
			install(github, gh({ win_x64 = { file = "g.zip", bin = "g.exe" } }))
			T.eq(calls[3].args[1], "C:\\Windows\\System32\\tar.exe")
			vim.fn.executable = function()
				return 0
			end
			calls = fake_programs(util, { inside = "g.exe" })
			install(github, gh({ win_x64 = { file = "g.zip", bin = "g.exe" } }))
			T.eq(calls[3].args[1], "tar")
		end)

		it("installs a module: one download for every system, no start script", function()
			local util = setup()
			local github = require(P .. ".sources.github")
			on({ "darwin_arm64" })
			local t = {
				name = "mod",
				bins = {},
				github = { repo = "own/rep", assets = {
					any = { file = "Mod.zip", bin = "Mod/Start.ps1" },
				} },
			}
			T.ok(github.available(t))
			fake_programs(util, { inside = "Mod/Start.ps1" })
			T.eq(install(github, t), { nil, { version = "v2.0.0", bins = {} } })
			T.eq(T.read(util.pkg_dir(t) .. "/Mod/Start.ps1"), "program")
			-- a system-specific download comes before `any`
			t.github.assets.darwin_arm64 = { file = "Mod-mac.zip", bin = "Mod/Start.ps1" }
			local calls = fake_programs(util, { inside = "Mod/Start.ps1" })
			install(github, t)
			T.has(calls[2].args[#calls[2].args], "/Mod-mac.zip")
		end)

		it("reports every failure and keeps the installed copy", function()
			local util = setup()
			local github = require(P .. ".sources.github")
			on({ "darwin_arm64" })
			local t = gh({ darwin_arm64 = { file = "g.tar.gz", bin = "g-2.0.0/g" } })
			T.write(util.pkg_dir(t) .. "/g-1/g", "old program")
			local function check(opts, expected)
				fake_programs(util, opts)
				local got = install(github, t)
				T.has(got[1], expected)
				T.eq(T.read(util.pkg_dir(t) .. "/g-1/g"), "old program")
			end
			check({ download_fails = true }, "download failed: 404")
			check({ unpack_fails = true }, "tar failed: corrupt")
			check({ empty = true }, "program not found in the download: g-2.0.0/g")
			T.stub(util, "swap_in", function()
				return false, "can't replace the current copy"
			end)
			check({}, "can't replace the current copy")
			util.swap_in = nil
			-- no release / no build for this system
			fake_run(util, function()
				return { code = 1, stderr = "offline" }
			end)
			T.has(install(github, t)[1], "no release found")
			on({ "linux_arm64_gnu", "linux_arm64" }, "linux")
			T.eq(install(github, t)[1], "no download for this system (linux_arm64_gnu / linux_arm64)")
			on({ "linux_x64" }, "linux")
			fake_programs(util, { unpack_fails = true })
			T.has(install(github, gh({ linux_x64 = { file = "g.zip", bin = "g" } }))[1], "unzip failed")
			fake_programs(util, { unpack_fails = true })
			T.has(install(github, gh({ linux_x64 = { file = "g.gz", bin = "g" } }))[1], "gzip failed")
		end)
	end)
end)

describe("tools operations", function()
	-- A fake source: install succeeds (or fails for names in `fail`), latest = `latest`.
	local function fake_source(state)
		state = state or {}
		local source = { name = "fake", running = 0, max_running = 0, installed = {} }
		function source.needs()
			return state.needs or {}
		end
		function source.available(tool)
			return not tool.unavailable
		end
		function source.latest(tool, cb)
			vim.schedule(function()
				if state.latest_fails then
					return cb(nil, "offline")
				end
				cb(state.latest or "2.0")
			end)
		end
		function source.install(tool, cb)
			source.running = source.running + 1
			source.max_running = math.max(source.max_running, source.running)
			vim.defer_fn(function()
				source.running = source.running - 1
				if state.fail and state.fail[tool.name] then
					return cb("broke")
				end
				source.installed[#source.installed + 1] = tool.name
				vim.fn.mkdir(require(P .. ".util").pkg_dir(tool), "p") -- as real sources do
				cb(nil, { version = state.latest or "2.0", bins = { [tool.bins[1]] = "bin/" .. tool.bins[1] } })
			end, 5)
		end
		return source
	end

	-- Operations over a fake recipe list (names a..), with copies placed where `where` says.
	local function setup_ops(names, where, state)
		local util, dir = setup()
		local list = {}
		for _, name in ipairs(names) do
			list[#list + 1] = { name = name, bins = { name .. "-bin" }, npm = { name }, unavailable = name == "na" }
		end
		package.loaded[P .. ".list"] = list
		local source = fake_source(state)
		local sources = require(P .. ".sources")
		T.stub(sources, "for_tool", function()
			return source
		end)
		local sys = T.tmpdir()
		T.stub(util, "system_path", sys)
		T.stub(util, "mason_bin", T.tmpdir())
		for name, place in pairs(where or {}) do
			if place == "system" then
				exe(sys, name .. "-bin")
			elseif place == "mason" then
				exe(util.mason_bin, name .. "-bin")
			elseif place == "ours" then
				local tool = { name = name }
				vim.fn.mkdir(util.pkg_dir(tool), "p")
				util.write_json(
					vim.fs.joinpath(util.pkg_dir(tool), "receipt.json"),
					{ source = "fake", version = "1.0", bins = {} }
				)
				exe(util.bin, name .. "-bin")
			end
		end
		return require(P .. ".operations"), source, util, list, dir
	end

	it("install: our copy of every tool that isn't ours yet, at most 4 at a time", function()
		local ops, source, util = setup_ops(
			{ "a", "b", "c", "d", "e", "f", "g", "na" },
			{ a = "ours", b = "mason", c = "system" }
		)
		local notes = notified(function()
			ops.install()
		end, 2)
		T.eq(notes[1].msg, "Installing: b, c, d, e, f, g")
		T.eq(notes[2].msg, "Install: 6 done (b, c, d, e, f, g)")
		T.eq(source.max_running, 4)
		local receipt = util.read_json(vim.fs.joinpath(util.pkg_dir({ name = "b" }), "receipt.json"))
		T.eq(receipt, { source = "fake", version = "2.0", bins = { ["b-bin"] = "bin/b-bin" } })
		T.ok(vim.uv.fs_stat(vim.fs.joinpath(util.bin, "b-bin" .. (util.is_win and ".cmd" or ""))))
	end)

	it("install missing: only tools found nowhere", function()
		local ops = setup_ops({ "a", "b", "c", "d" }, { a = "ours", b = "mason", c = "system" })
		local notes = notified(function()
			ops.install(nil, true)
		end, 2)
		T.eq(notes[1].msg, "Installing: d")
		T.eq(notes[2].msg, "Install: 1 done (d)")
		notes = notified(function()
			ops.install(nil, true)
		end)
		T.has(notes[1].msg, "Nothing missing.")
		notes = notified(function()
			ops.install()
		end, 2)
		T.eq(notes[2].msg, "Install: 2 done (b, c)")
		notes = notified(function()
			ops.install()
		end)
		T.eq(notes[1].msg, "All tools already use our copy.")
	end)

	it("an empty name list (a command typed without names) means every tool", function()
		local ops, _, util = setup_ops({ "a", "b" }, { a = "mason" }, { latest = "2.0" })
		local notes = notified(function()
			ops.install({})
		end, 2)
		T.eq(notes[2].msg, "Install: 2 done (a, b)")
		local log = T.read(util.log_file)
		T.has(log, "] install a from fake\n")
		notes = notified(function()
			ops.update({})
		end)
		T.eq(notes[1].msg, "All our tools are up to date.")
	end)

	it("lists several tools in one message", function()
		local ops, _, util = setup_ops({ "a", "b", "c", "d" }, { c = "mason", d = "system" }, {
			fail = { a = true, b = true },
			needs = {},
		})
		local notes = notified(function()
			ops.install({ "a", "b", "x1", "x2" })
		end, 3)
		T.eq(notes[1].msg, "Unknown tool(s): x1, x2 (see :Tools)")
		T.eq(notes[3].msg, "Install: 0 done, 2 failed\na: broke\nb: broke\n(details: :ToolsLog)")
		T.has(T.read(util.log_file), "] a: broke\n")
		notes = notified(function()
			ops.update({ "c", "d" })
		end)
		T.has(notes[1].msg, ":ToolsInstall <name> installs our copy):\nc (Mason), d (system)")
		ops = setup_ops({ "a" }, {}, { needs = { "no-such-helper-x", "no-such-helper-y" } })
		notes = notified(function()
			ops.install({ "a" })
		end, 2)
		T.has(
			notes[2].msg,
			"a: needs no-such-helper-x (install no-such-helper-x), no-such-helper-y (install no-such-helper-y)"
		)
	end)

	it("install by name: also tools that are ours already; unknown names and failures are reported", function()
		local ops = setup_ops({ "a", "b", "c" }, { a = "ours" }, { fail = { c = true } })
		local notes = notified(function()
			ops.install({ "a", "zzz", "c" })
		end, 3)
		T.eq(notes[1].msg, "Unknown tool(s): zzz (see :Tools)")
		T.eq(notes[1].level, vim.log.levels.WARN)
		T.eq(notes[2].msg, "Installing: a, c")
		T.eq(notes[3].msg, "Install: 1 done, 1 failed\nc: broke\n(details: :ToolsLog)")
		T.eq(notes[3].level, vim.log.levels.WARN)
		notes = notified(function()
			ops.install({ "zzz" })
		end, 2)
		T.has(notes[2].msg, "All tools already use our copy")
	end)

	it("install: reports missing helper programs with how to get them", function()
		local ops = setup_ops({ "a" }, {}, { needs = { "no-such-helper-xyz" } })
		local notes = notified(function()
			ops.install({ "a" })
		end, 2)
		T.eq(
			notes[2].msg,
			"Install: 0 done, 1 failed\na: needs no-such-helper-xyz (install no-such-helper-xyz)\n(details: :ToolsLog)"
		)
	end)

	it("after a change: starts new language servers and redraws the :Tools window", function()
		local ops = setup_ops({ "a" })
		local enabled, redrawn = 0, 0
		T.stub(package.loaded, "alexander.plugins.diagnostics.lsp.mason-lspconfig", {
			enable_found = function()
				enabled = enabled + 1
			end,
		})
		T.stub(package.loaded, P .. ".window", {
			refresh = function()
				redrawn = redrawn + 1
			end,
		})
		notified(function()
			ops.install({ "a" })
		end, 2)
		T.wait(function()
			return enabled == 1 and redrawn == 1
		end)
		-- without the LSP bridge (e.g. the installer test): nothing breaks
		package.loaded["alexander.plugins.diagnostics.lsp.mason-lspconfig"] = { other = true }
		notified(function()
			ops.install({ "a" })
		end, 2)
		T.wait(function()
			return redrawn == 2
		end)
	end)

	it("update: newer versions of our copies; Mason/system copies are only listed", function()
		local ops, source = setup_ops({ "a", "b", "c", "d" }, { a = "ours", b = "ours", c = "mason" }, {
			latest = "2.0",
		})
		local notes = notified(function()
			ops.update()
		end, 2)
		T.eq(
			notes[1].msg,
			"Not updated here (managed by Mason or the system; :ToolsInstall <name> installs our copy):\nc (Mason)"
		)
		T.eq(notes[2].msg, "Updated:\na 1.0 → 2.0\nb 1.0 → 2.0")
		T.eq(source.installed, { "a", "b" })
		notes = notified(function()
			ops.update({ "a" })
		end)
		T.eq(notes[1].msg, "All our tools are up to date.")
		-- nothing of ours: nothing to do
		notes = T.notifications()
		ops.update({ "d" })
		vim.wait(50)
		T.eq(notes, {})
	end)

	it("update: reports tools whose version can't be checked or whose install fails", function()
		local ops = setup_ops({ "a" }, { a = "ours" }, { latest_fails = true })
		local notes = notified(function()
			ops.update()
		end)
		T.eq(notes[1].msg, "Update: 0 done, 1 failed\na: couldn't check the newest version: offline\n(details: :ToolsLog)")
		ops = setup_ops({ "a", "b" }, { a = "ours", b = "ours" }, { latest = "3.0", fail = { b = true } })
		notes = notified(function()
			ops.update()
		end, 2)
		T.eq(notes[1].msg, "Updated:\na 1.0 → 3.0")
		T.eq(notes[2].msg, "Update: 1 done, 1 failed\nb: broke\n(details: :ToolsLog)")
	end)

	it("uninstall: removes our copy only", function()
		local ops, source, util = setup_ops({ "a", "b" }, { a = "ours", b = "system" })
		local cleaned = {}
		source.uninstall = function(tool, cb)
			cleaned[#cleaned + 1] = tool.name
			cb()
		end
		local notes = notified(function()
			ops.uninstall({ "a", "b" })
		end, 2)
		T.eq(notes[1].msg, "b: no copy of ours installed")
		T.eq(notes[2].msg, "Removed our copy of a")
		T.eq(cleaned, { "a" })
		T.eq(vim.uv.fs_stat(util.pkg_dir({ name = "a" })), nil)
		T.eq(vim.uv.fs_stat(vim.fs.joinpath(util.bin, "a-bin")), nil)
		-- a source without extra cleanup
		ops, source, util = setup_ops({ "a" }, { a = "ours" })
		notes = notified(function()
			ops.uninstall({ "a" })
		end)
		T.eq(notes[1].msg, "Removed our copy of a")
		notes = T.notifications()
		ops.uninstall()
		vim.wait(20)
		T.eq(notes, {})
	end)
end)

describe("tools window", function()
	local function open(names, where)
		local util = setup()
		local list = {}
		for _, name in ipairs(names) do
			list[#list + 1] = { name = name, bins = { name .. "-bin" }, npm = { name } }
		end
		list[#list + 1] = { name = "aa-none", bins = { "x" }, github = { repo = "o/r", assets = {} } }
		package.loaded[P .. ".list"] = list
		local sys = T.tmpdir()
		T.stub(util, "system_path", sys)
		T.stub(util, "mason_bin", T.tmpdir())
		for name, place in pairs(where or {}) do
			exe(place == "system" and sys or util.mason_bin, name .. "-bin")
		end
		local ops = require(P .. ".operations")
		local calls = {}
		for _, fn in ipairs({ "install", "update", "uninstall" }) do
			T.stub(ops, fn, function(...)
				calls[#calls + 1] = { fn, ... }
			end)
		end
		local window = require(P .. ".window")
		window.open()
		return window, calls, util
	end

	local function press(keys)
		vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
	end

	it("lists every tool, sorted, with where its copies are", function()
		local window = open({ "zz", "mm", "bb" }, { mm = "system", bb = "mason" })
		local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
		T.has(lines[2], "I install all ours   M install missing")
		T.eq(vim.trim(lines[5]), "– aa-none                      not available on this system (no build published)")
		T.has(lines[6], "✓ bb")
		T.has(lines[6], "Mason")
		T.has(lines[7], "✓ mm")
		T.has(lines[7], "system ")
		T.eq(vim.trim(lines[8]), "✗ zz                           missing")
		T.eq(vim.api.nvim_win_get_cursor(0)[1], 5)
		vim.cmd("close")
		window.refresh() -- closed: nothing happens
	end)

	it("is a centred, read-only, unlisted window that goes away when closed", function()
		local window = open({ "bb", "cc", "dd" })
		local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
		local cfg = vim.api.nvim_win_get_config(win)
		T.eq(cfg.height, 4 + 4 + 1) -- 4 tools + 4 header lines + 1
		T.eq(cfg.width, math.min(120, vim.o.columns - 4))
		T.eq(cfg.row, math.floor((vim.o.lines - cfg.height) / 2) - 1)
		T.eq(cfg.col, math.floor((vim.o.columns - cfg.width) / 2))
		T.eq({ vim.bo[buf].buflisted, vim.bo[buf].modifiable, vim.bo[buf].bufhidden }, { false, false, "wipe" })
		for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 4, -1, false)) do
			T.eq(line:sub(1, 1), " ")
		end
		for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
			T.eq({ map.lhs, map.nowait, map.silent }, { map.lhs, 1, 1 })
		end
		vim.api.nvim_feedkeys("q", "x", false)
		T.eq(vim.api.nvim_get_mode().mode, "n")
		T.ok(not vim.api.nvim_buf_is_valid(buf), "buffer wiped")
		window.refresh()
	end)

	it("marks unused copies", function()
		local window, _, util = open({ "bb" }, { bb = "system" })
		exe(util.mason_bin, "bb-bin")
		window.refresh()
		local line = vim.api.nvim_buf_get_lines(0, 5, 6, false)[1]
		T.has(line, "Mason  ·  system ")
		T.has(line, "(unused)")
		vim.cmd("close")
	end)

	it("runs the keys on the tool under the cursor", function()
		local _, calls = open({ "bb", "cc" })
		vim.api.nvim_win_set_cursor(0, { 6, 0 })
		press("i")
		press("u")
		press("x")
		press("I")
		press("M")
		press("U")
		vim.api.nvim_win_set_cursor(0, { 1, 0 })
		press("i") -- header line: no tool
		T.eq(calls, {
			{ "install", { "bb" } },
			{ "update", { "bb" } },
			{ "uninstall", { "bb" } },
			{ "install" },
			{ "install", nil, true },
			{ "update" },
		})
		press("r")
		press("q")
		T.ok(vim.bo.filetype ~= "" or vim.api.nvim_win_get_config(0).relative == "")
	end)

	it("opens the log and closes with Esc", function()
		local _, _, util = open({ "bb" })
		util.log("hello")
		local float = vim.api.nvim_get_current_win()
		press("l")
		T.same_file(vim.api.nvim_buf_get_name(0), util.log_file)
		T.ok(not vim.api.nvim_win_is_valid(float), "the :Tools window closes first")
		vim.cmd("close")
		open({ "bb" })
		local win = vim.api.nvim_get_current_win()
		press("<Esc>")
		T.ok(not vim.api.nvim_win_is_valid(win))
		vim.cmd("silent! %bwipeout!")
	end)
end)

describe("tools health and commands", function()
	local function capture_health()
		local out = {}
		for _, kind in ipairs({ "start", "ok", "info", "warn", "error" }) do
			T.stub(vim.health, kind, function(msg, advice)
				out[#out + 1] = { kind, msg, advice }
			end)
		end
		return out
	end
	local function find(out, kind, text)
		for _, e in ipairs(out) do
			if e[1] == kind and e[2]:find(text, 1, true) then
				return e
			end
		end
	end

	it("checks the search path, helpers, tools and outside programs", function()
		local util = setup()
		local list = {
			{ name = "ours", bins = { "ours-bin" }, npm = { "x" }, purpose = "p" },
			{ name = "masononly", bins = { "mo-bin" }, npm = { "x" }, purpose = "p" },
			{ name = "two", bins = { "two-bin" }, npm = { "x" }, purpose = "p" },
			{ name = "gone", bins = { "gone-bin" }, npm = { "x" }, purpose = "formats" },
			{ name = "nobuild", bins = { "nb" }, github = { repo = "o/r", assets = {} }, purpose = "p" },
			{ name = "stub", bins = { "stub-bin" }, npm = { "x" }, purpose = "p", verify = true },
			{ name = "stub2", bins = { "stub2-bin" }, npm = { "x" }, purpose = "p", verify = true },
		}
		package.loaded[P .. ".list"] = list
		local sys = T.tmpdir()
		T.stub(util, "system_path", sys)
		T.stub(util, "mason_bin", T.tmpdir())
		local function ours(name, bin)
			vim.fn.mkdir(util.pkg_dir({ name = name }), "p")
			util.write_json(vim.fs.joinpath(util.pkg_dir({ name = name }), "receipt.json"), {
				source = "npm",
				version = "1",
				bins = {},
			})
			exe(util.bin, bin)
		end
		ours("ours", "ours-bin")
		exe(util.mason_bin, "mo-bin")
		exe(util.mason_bin, "two-bin")
		exe(sys, "two-bin")
		ours("stub", "stub-bin")
		exe(sys, "stub-bin")
		exe(sys, "stub2-bin")
		local system = vim.system
		T.stub(vim, "system", function(args, opts)
			if args[2] == "--version" then
				return {
					wait = function()
						return { code = 1 }
					end,
				}
			end
			return system(args, opts)
		end)
		local tools = require(P)
		local health = require(P .. ".health")
		T.env("PATH", "/elsewhere" .. util.path_sep .. (vim.env.PATH or ""))
		local out = capture_health()
		health.check()
		T.ok(find(out, "warn", "Our tools folder is not first"))
		T.ok(find(out, "ok", "ours: ours 1 (npm) — Neovim uses ours"))
		local w = find(out, "warn", "masononly: Mason — Neovim uses Mason, not our own copy")
		T.eq(w[3], { ":ToolsInstall masononly" })
		T.ok(find(out, "warn", "two: Mason, system "))
		T.eq(find(out, "warn", "gone: missing (formats)")[3], { ":ToolsInstall gone" })
		T.ok(find(out, "info", "nobuild: not available on this system"))
		T.ok(find(out, "info", "is on the search path but doesn't run (ignored); Neovim uses ours"))
		T.ok(find(out, "warn", "stub2: "))
		T.ok(find(out, "info", "Also needed, can't be checked here"))
		-- search path in order
		T.env("PATH", util.bin .. util.path_sep .. "x")
		out = capture_health()
		health.check()
		T.ok(find(out, "ok", "Order: ours"))
		T.ok(tools.list == list)
	end)

	it("reports a tool with other copies unused, helpers and outside programs", function()
		local util = setup()
		package.loaded[P .. ".list"] = { { name = "a", bins = { "a-bin" }, npm = { "x" }, purpose = "p" } }
		T.stub(util, "system_path", T.tmpdir())
		T.stub(util, "mason_bin", T.tmpdir())
		vim.fn.mkdir(util.pkg_dir({ name = "a" }), "p")
		util.write_json(vim.fs.joinpath(util.pkg_dir({ name = "a" }), "receipt.json"), { source = "npm", version = "1" })
		exe(util.bin, "a-bin")
		exe(util.mason_bin, "a-bin")
		local platform = require(P .. ".platform")
		T.stub(platform, "prerequisites", function()
			return { "no-such-helper-xyz", vim.fn.fnamemodify(vim.v.progpath, ":t:r") }
		end)
		T.stub(platform, "platform", function()
			return "darwin", "arm64"
		end)
		T.stub(platform, "rosetta", function()
			return false
		end)
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "info", "System: darwin arm64 (Rosetta 2: no)"))
		T.ok(find(out, "info", "a: ours 1 (npm), Mason — Neovim uses ours (other copies unused)"))
		T.eq(find(out, "warn", "no-such-helper-xyz: not found")[3], { "Install: install no-such-helper-xyz" })
		T.ok(find(out, "ok", vim.fn.fnamemodify(vim.v.progpath, ":t:r") .. ": "))
		local external = 0
		for _, e in ipairs(out) do
			if (e[1] == "ok" or e[1] == "warn") and (e[2]:match("^git:") or e[2]:match("^git: not found")) then
				external = external + 1
			end
		end
		T.eq(external, 1)
		platform.rosetta = function()
			return true
		end
		platform.platform = function()
			return "linux", "x64", "gnu"
		end
		out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "info", "System: linux x64 gnu"))
	end)

	it("shows Rosetta only on Apple Silicon Macs", function()
		setup()
		package.loaded[P .. ".list"] = {}
		local platform = require(P .. ".platform")
		local system = { "darwin", "arm64" }
		T.stub(platform, "platform", function()
			return system[1], system[2]
		end)
		T.stub(platform, "rosetta", function()
			return true
		end)
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "info", "System: darwin arm64 (Rosetta 2: yes)"))
		for _, sys in ipairs({ { "darwin", "x64" }, { "linux", "arm64" } }) do
			system = sys
			out = capture_health()
			require(P .. ".health").check()
			T.ok(find(out, "info", "System: " .. sys[1] .. " " .. sys[2]))
			T.ok(not find(out, "info", "Rosetta"), sys[1] .. " " .. sys[2])
		end
	end)

	it("doesn't ask for our own copy where none is published", function()
		local util = setup()
		package.loaded[P .. ".list"] = {
			{ name = "nobuild", bins = { "nb-bin" }, github = { repo = "o/r", assets = {} }, purpose = "p" },
		}
		T.stub(util, "system_path", T.tmpdir())
		T.stub(util, "mason_bin", T.tmpdir())
		exe(util.mason_bin, "nb-bin")
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "info", "Neovim uses Mason (no build of our own is published for this system)"))
		T.eq(find(out, "warn", "nobuild"), nil)
		-- Our own copy (installed earlier) is simply fine.
		vim.fn.mkdir(util.pkg_dir({ name = "nobuild" }), "p")
		util.write_json(vim.fs.joinpath(util.pkg_dir({ name = "nobuild" }), "receipt.json"), {
			source = "github",
			version = "1",
			bins = {},
		})
		exe(util.bin, "nb-bin")
		util.mason_bin = T.tmpdir()
		out = capture_health()
		require(P .. ".health").check()
		T.eq(find(out, "info", "nobuild"), nil)
	end)

	it("finds our folder first in the search path even when its name has special characters", function()
		local dir = T.tmpdir() .. "/tools (copy)-1"
		T.env("NVIM_TOOLS_DIR", dir)
		T.fresh(P)
		local util = require(P .. ".util")
		package.loaded[P .. ".list"] = {}
		T.env("PATH", util.bin .. util.path_sep .. "/usr/bin")
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "ok", "Order: ours (" .. vim.fn.fnamemodify(util.bin, ":~") .. ") → Mason → system"))
	end)

	it("accepts another name for a program (cc: gcc, clang or cl) and says how to get missing ones", function()
		setup()
		package.loaded[P .. ".list"] = {}
		local found = { clang = "/usr/bin/clang", git = "/usr/bin/git" }
		T.stub(vim.fn, "exepath", function(name)
			return found[name] or ""
		end)
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "ok", "cc: /usr/bin/clang"))
		T.ok(find(out, "ok", "git: /usr/bin/git"))
		local w = find(out, "warn", "rg: not found — live grep (<leader>fw), grug-far")
		T.eq(w[3], {
			"Install: ripgrep: brew install ripgrep / apt install ripgrep / winget install BurntSushi.ripgrep.MSVC",
		})
	end)

	it("doesn't ask for ImageMagick on Windows (no pictures there)", function()
		setup()
		package.loaded[P .. ".list"] = {}
		local os_name = "win"
		T.stub(require(P .. ".platform"), "platform", function()
			return os_name, "x64"
		end)
		T.stub(vim.fn, "exepath", function()
			return ""
		end)
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "info", "magick: not needed on this system"))
		T.eq(find(out, "warn", "magick"), nil)
		T.ok(find(out, "warn", "codex: not found"))
		os_name = "linux"
		out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "warn", "magick: not found"))
	end)

	it("looks for clang-cl on Windows on ARM", function()
		setup()
		package.loaded[P .. ".list"] = {}
		local platform = require(P .. ".platform")
		T.stub(platform, "platform", function()
			return "win", "arm64"
		end)
		local found = ""
		T.stub(vim.fn, "exepath", function(name)
			return name == "clang-cl" and found or ""
		end)
		T.stub(vim.fn, "executable", function()
			return 1
		end)
		local vswhere = "C:\\VS\\VC\\Tools\\Llvm\\ARM64\\bin\\clang-cl.exe\r\n"
		local asked
		T.env("ProgramFiles(x86)", nil)
		T.stub(vim, "system", function(args)
			asked = args[1]
			return {
				wait = function()
					return { stdout = vswhere }
				end,
			}
		end)
		local out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "ok", "clang-cl (Avante's build on Windows ARM): C:\\VS\\VC\\Tools\\Llvm\\ARM64\\bin\\clang-cl.exe"))
		T.eq(asked, "C:\\Program Files (x86)\\Microsoft Visual Studio\\Installer\\vswhere.exe")
		vim.env["ProgramFiles(x86)"] = "D:\\PF86"
		require(P .. ".health").check()
		T.eq(asked, "D:\\PF86\\Microsoft Visual Studio\\Installer\\vswhere.exe")
		vswhere = ""
		out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "warn", "clang-cl: not found"))
		found = "C:\\clang-cl.exe"
		out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "ok", "C:\\clang-cl.exe"))
		vim.fn.executable = function()
			return 0
		end
		found = ""
		out = capture_health()
		require(P .. ".health").check()
		T.ok(find(out, "warn", "clang-cl: not found"))
		-- only Windows on ARM needs it
		for _, sys in ipairs({ { "win", "x64" }, { "linux", "arm64" } }) do
			platform.platform = function()
				return sys[1], sys[2]
			end
			out = capture_health()
			require(P .. ".health").check()
			T.ok(not find(out, "warn", "clang-cl") and not find(out, "ok", "clang-cl"), sys[1] .. " " .. sys[2])
		end
	end)

	it("puts our folder, then Mason's, first in the search path once, and creates the commands", function()
		local util = setup()
		local tools = require(P)
		T.env("PATH", "/usr/bin")
		tools.setup()
		T.eq(vim.env.PATH, table.concat({ util.bin, util.mason_bin, "/usr/bin" }, util.path_sep))
		T.eq(util.system_path, "/usr/bin")
		tools.setup()
		T.eq(vim.env.PATH, table.concat({ util.bin, util.mason_bin, "/usr/bin" }, util.path_sep))
		local cmds = vim.api.nvim_get_commands({})
		for _, name in ipairs({
			"Tools",
			"ToolsInstall",
			"ToolsInstallMissing",
			"ToolsUpdate",
			"ToolsUninstall",
			"ToolsLog",
		}) do
			T.ok(cmds[name], name)
		end
		T.eq(cmds.ToolsInstallAll, nil)
		-- the commands call the installer
		local ops = require(P .. ".operations")
		local calls = {}
		for _, fn in ipairs({ "install", "update", "uninstall" }) do
			T.stub(ops, fn, function(...)
				calls[#calls + 1] = { fn, ... }
			end)
		end
		T.stub(require(P .. ".window"), "open", function()
			calls[#calls + 1] = { "open" }
		end)
		vim.cmd("ToolsInstall")
		vim.cmd("ToolsInstall prettier stylua")
		vim.cmd("ToolsInstallMissing")
		vim.cmd("ToolsUpdate black")
		vim.cmd("ToolsUninstall black")
		vim.cmd("Tools")
		T.eq(calls, {
			{ "install", {} },
			{ "install", { "prettier", "stylua" } },
			{ "install", nil, true },
			{ "update", { "black" } },
			{ "uninstall", { "black" } },
			{ "open" },
		})
		T.eq(vim.fn.getcompletion("ToolsInstall sty", "cmdline"), { "stylua" })
		util.log("x")
		vim.cmd("ToolsLog")
		T.same_file(vim.api.nvim_buf_get_name(0), util.log_file)
		vim.cmd("silent! %bwipeout!")
		-- the public functions reach their files
		T.eq(tools.copies({ system = "/s" }), { "system /s" })
		T.eq(type(tools.platform()), "string")
		T.eq(type(tools.rosetta()), "boolean")
		T.eq(tools.find_in("", "x"), nil)
		T.eq(type(tools.hint("npm")), "string")
		T.eq(type(tools.prerequisites()), "table")
		T.eq(tools.receipt({ name = "none" }), nil)
		T.eq(tools.available({ npm = { "x" } }), true)
	end)
end)

describe("tools list", function()
	it("has a valid recipe for every tool", function()
		setup()
		local list = require(P .. ".list")
		local platforms = {}
		for _, os_name in ipairs({ "darwin", "linux", "win" }) do
			for _, arch in ipairs({ "arm64", "x64" }) do
				platforms[os_name .. "_" .. arch] = true
				if os_name == "linux" then
					platforms[os_name .. "_" .. arch .. "_gnu"] = true
					platforms[os_name .. "_" .. arch .. "_musl"] = true
				end
			end
		end
		platforms.any = true -- one download for every system
		local seen = {}
		T.ok(#list > 0)
		for _, tool in ipairs(list) do
			local where = tostring(tool.name)
			T.ok(type(tool.name) == "string" and tool.name:match("^[%w._-]+$"), where .. ": name")
			T.ok(not seen[tool.name], where .. ": listed twice")
			seen[tool.name] = true
			T.ok(type(tool.bins) == "table", where .. ": bins")
			-- no programs only for a module downloaded from GitHub (its files count as installed)
			T.ok(#tool.bins > 0 or tool.github ~= nil, where .. ": bins")
			T.ok(type(tool.purpose) == "string" and tool.purpose ~= "", where .. ": purpose")
			local count = (tool.npm and 1 or 0) + (tool.pypi and 1 or 0) + (tool.github and 1 or 0)
			T.eq(count, 1, where .. ": exactly one source")
			if tool.npm then
				T.ok(type(tool.npm) == "table" and #tool.npm > 0, where .. ": npm packages")
			elseif tool.pypi then
				T.eq(type(tool.pypi), "string", where .. ": pypi")
			else
				T.has(tool.github.repo, "^[%w._-]+/[%w._-]+$", true)
				T.ok(next(tool.github.assets), where .. ": no downloads")
				for key, asset in pairs(tool.github.assets) do
					T.ok(platforms[key], where .. ": unknown platform " .. key)
					T.eq(type(asset.file), "string", where .. ": file")
					T.eq(type(asset.bin), "string", where .. ": bin")
				end
			end
		end
	end)
end)
