-- Whole-config test on a fresh machine (.github/workflows/config-test.yml). Plugins were installed by
-- `Lazy! restore` (lockfile versions). Fails on real errors; expected warnings (logins, licenses) are only listed.
local failures, warnings = {}, {}
local function say(s)
	io.stdout:write(s, "\n")
end
local function fail(s)
	failures[#failures + 1] = s
	say("FAIL " .. s)
end
local real_error = { "Failed to run `config`", "Failed to load", "Error executing", "stack traceback", "E5108", "attempt to" }
vim.notify = function(msg, level)
	msg = tostring(msg)
	if (level or 0) >= vim.log.levels.WARN then
		for _, pat in ipairs(real_error) do
			if msg:find(pat, 1, true) then
				return fail("error message: " .. msg:gsub("\n", " | "):sub(1, 300))
			end
		end
		warnings[#warnings + 1] = msg:gsub("\n", " | "):sub(1, 200)
	end
end
say(("System: %s %s, %s"):format(vim.uv.os_uname().sysname, vim.uv.os_uname().machine, tostring(vim.version())))

-- 1. Every plugin is installed; every build step succeeds.
local Config = require("lazy.core.config")
local with_build = {}
for name, plugin in pairs(Config.plugins) do
	if not plugin._.installed then
		fail("plugin not installed: " .. name)
	elseif plugin.build then
		with_build[#with_build + 1] = name
	end
end
say(("plugins: %d active, %d with a build step: %s"):format(vim.tbl_count(Config.plugins), #with_build, table.concat(with_build, ", ")))
require("lazy").build({ plugins = with_build, wait = true, show = false })
for _, name in ipairs(with_build) do
	for _, task in ipairs(Config.plugins[name]._.tasks or {}) do
		if task:has_errors() then
			fail(("build of %s: %s"):format(name, vim.trim(task:get_log(vim.log.levels.ERROR) or "?"):gsub("\n", " | "):sub(1, 300)))
		end
	end
end

-- 2. Tools (own installer).
local tools = require("alexander.tools")
local installed = false
local notify = vim.notify
vim.notify = function(msg, level)
	if tostring(msg):match("^Install:") or tostring(msg):match("^Nothing missing") then
		installed = true
		say("tools: " .. tostring(msg):gsub("\n", " | "))
		if tostring(msg):match("failed") then
			fail("tools: " .. tostring(msg):gsub("\n", " | "):sub(1, 300))
		end
		return
	end
	notify(msg, level)
end
tools.install()
if not vim.wait(1200000, function()
	return installed
end, 500) then
	fail("tools install did not finish")
end
vim.notify = notify

-- 3. Load every plugin (runs every plugin's setup/config).
vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
local ok, err = pcall(vim.cmd, "Lazy load all")
if not ok then
	fail("Lazy load all: " .. tostring(err):sub(1, 300))
end
say("loaded: " .. #vim.tbl_filter(function(p)
	return p._.loaded
end, vim.tbl_values(Config.plugins)) .. " plugins")

-- 4. Real files: language server attaches, Treesitter colours, formatting.
local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/src", "p")
local files = {
	{ "a.lua", { "local   x={1,2}", "print(x)" }, "lua_ls", "lua" },
	{ "a.ts", { "const s: string = 'a';", "console.log(s.length);" }, "tsc", "typescript" },
	{ "a.py", { "import os", "print(os.getcwd())" }, "pyright", "python" },
	{ "src/main.rs", { "fn main() { println!(\"hi\"); }" }, "rust_analyzer", "rust" },
	{ "a.json", { '{ "a": 1 }' }, nil, "json" },
	{ "README.md", { "# Title", "", "text" }, nil, "markdown" },
}
vim.fn.writefile({ "{}" }, root .. "/package.json")
vim.fn.writefile({ "[package]", 'name = "t"', 'version = "0.1.0"', 'edition = "2021"' }, root .. "/Cargo.toml")
for _, f in ipairs(files) do
	local path = root .. "/" .. f[1]
	vim.fn.writefile(f[2], path)
	vim.cmd("edit " .. vim.fn.fnameescape(path))
	local buf = vim.api.nvim_get_current_buf()
	vim.wait(1500, function()
		return vim.treesitter.highlighter.active[buf] ~= nil
	end, 100)
	local ts = vim.treesitter.highlighter.active[buf] ~= nil
	if not ts then
		fail(f[1] .. ": no Treesitter highlighting (" .. f[4] .. ")")
	end
	local lsp = "-"
	if f[3] then
		local attached = vim.wait(90000, function()
			local c = vim.lsp.get_clients({ bufnr = buf, name = f[3] })[1]
			return c ~= nil and c.initialized
		end, 300)
		if attached then
			lsp = f[3]
		else
			fail(f[1] .. ": language server " .. f[3] .. " did not attach")
		end
	end
	say(("ok   %-12s treesitter=%s lsp=%s"):format(f[1], tostring(ts), lsp))
end
vim.cmd("edit " .. vim.fn.fnameescape(root .. "/a.lua"))
local fok, ferr = pcall(require("conform").format, { async = false, timeout_ms = 20000, lsp_format = "never" })
local first = vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]
if fok and first == "local x = { 1, 2 }" then
	say("ok   formatting (conform + stylua)")
else
	fail("formatting: " .. tostring(ferr or first))
end

-- 5. Health checks: errors fail, warnings are listed.
vim.cmd("checkhealth lazy alexander.tools vim.lsp nvim-treesitter")
local health = vim.api.nvim_buf_get_lines(0, 0, -1, false)
for _, line in ipairs(health) do
	if line:match("ERROR") then
		fail("health: " .. line)
	elseif line:match("WARNING") then
		warnings[#warnings + 1] = "health: " .. line
	end
end

say(("\n%d warning(s) to review:"):format(#warnings))
for _, w in ipairs(warnings) do
	say("  - " .. w)
end
say(#failures == 0 and "ALL PASSED" or (#failures .. " FAILURE(S)"))
vim.cmd("cquit " .. #failures)
