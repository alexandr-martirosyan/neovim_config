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

-- 1. Every plugin is installed.
local Config = require("lazy.core.config")
for name, plugin in pairs(Config.plugins) do
	if not plugin._.installed then
		fail("plugin not installed: " .. name)
	end
end
say(("plugins: %d active, all installed"):format(vim.tbl_count(Config.plugins)))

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

-- Build results really exist (lazy keeps no build log after the run). Required ones fail the test, optional extras
-- (the plugin works without them) are warnings.
local ext = vim.fn.has("win32") == 1 and "dll" or "so"
local root_dir = Config.options.root
local builds = {
	{ "avante.nvim (native libraries)", true, function()
		return pcall(require, "avante_acp")
	end },
	{ "nvim-treesitter (test parsers)", true, function()
		for _, lang in ipairs(require("alexander.plugins.nvim-treesitter.nvim-treesitter").parsers) do
			if not pcall(vim.treesitter.language.add, lang) then
				return false, lang
			end
		end
		return true
	end },
	{ "telescope-fzf-native (fast sorter)", false, function()
		return vim.uv.fs_stat(root_dir .. "/telescope-fzf-native.nvim/build/libfzf." .. ext) ~= nil
	end },
	{ "LuaSnip jsregexp (regex transforms)", false, function()
		return pcall(require, "luasnip-jsregexp")
	end },
}
for _, b in ipairs(builds) do
	local ok_build, detail = b[3]()
	if ok_build then
		say("ok   build: " .. b[1])
	elseif b[2] then
		fail("build missing: " .. b[1] .. (type(detail) == "string" and (" (" .. detail .. ")") or ""))
	else
		warnings[#warnings + 1] = "optional build missing: " .. b[1]
	end
end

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
			local log = vim.fn.readfile(vim.lsp.log.get_filename())
			for k = math.max(1, #log - 12), #log do
				say("     lsp.log: " .. log[k]:sub(1, 220))
			end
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
