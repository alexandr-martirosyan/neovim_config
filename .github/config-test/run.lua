-- Whole-config test on a fresh machine (.github/workflows/config-test.yml). Plugins were installed by
-- `Lazy! restore` (lockfile versions). Fails on real errors; expected warnings (logins, licenses) are only listed.
-- Never outlive the caller, at most 45 minutes (tool installs on CI machines included) (.github/watchdog.lua).
dofile(
	vim.fs.joinpath(
		vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))),
		"watchdog.lua"
	)
).start(2700)
local failures, warnings = {}, {}
local function say(s)
	io.stdout:write(s, "\n")
end
local function fail(s)
	failures[#failures + 1] = s
	say("FAIL " .. s)
end
local real_error =
	{ "Failed to run `config`", "Failed to load", "Error executing", "stack traceback", "E5108", "attempt to" }
---@diagnostic disable-next-line: duplicate-set-field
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

-- 2. Tools (own installer). On a test machine (GitHub sets CI=true) our copy of every tool is installed. On your own
-- machines the test changes nothing: it only checks (the health section below warns about tools that aren't ours).
local tools = require("alexander.tools")
if vim.env.CI == "true" then
	local installed = false
	local notify = vim.notify
	---@diagnostic disable-next-line: duplicate-set-field
	vim.notify = function(msg, level)
		if tostring(msg):match("^Install:") or tostring(msg):match("^All tools already") then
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
else
	say("tools: not installing (not a CI machine); checked by the health section")
end

-- 3. Load every plugin (runs every plugin's setup/config).
vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy" })
local ok, err = pcall(function()
	vim.cmd("Lazy load all")
end)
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
	{
		"avante.nvim (native libraries)",
		true,
		-- Both ACP (Codex/Claude) and LLM (Avante's own providers) parts must load; a stale prebuilt download on
		-- Windows had avante_acp but no avante_llm (Dec 2026).
		function()
			for _, lib in ipairs({ "avante_acp", "avante_llm" }) do
				if not pcall(require, lib) then
					return false, lib .. " missing"
				end
			end
			return true
		end,
	},
	{
		"nvim-treesitter (test parsers)",
		true,
		function()
			local parsers = require("alexander.plugins.nvim-treesitter.nvim-treesitter").parsers
			-- Test machines list a few parsers (NVIM_TS_PARSERS); a normal machine has "all" → check the installed ones.
			if type(parsers) ~= "table" then
				parsers = require("nvim-treesitter").get_installed()
			end
			for _, lang in ipairs(parsers) do
				if not pcall(vim.treesitter.language.add, lang) then
					return false, lang
				end
			end
			return true
		end,
	},
	{
		"telescope-fzf-native (fast sorter)",
		false,
		function()
			return vim.uv.fs_stat(root_dir .. "/telescope-fzf-native.nvim/build/libfzf." .. ext) ~= nil
		end,
	},
	{
		"LuaSnip jsregexp (regex transforms)",
		false,
		function()
			return pcall(require, "luasnip-jsregexp")
		end,
	},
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
	{ "src/main.rs", { 'fn main() { println!("hi"); }' }, "rust_analyzer", "rust" },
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
			return c ~= nil and c.initialized == true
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
-- Python: a package that is installed only in the project's own virtual environment is found (lspconfig/pyright.lua).
-- The second import proves that pyright has reported on the file. pyright runs the environment's Python to ask for its
-- folders, so this needs a real one: uv makes it from a Python that is already installed.
do
	vim.env.VIRTUAL_ENV, vim.env.CONDA_PREFIX = nil, nil -- (an activated environment would be used instead)
	local project = root .. "/py"
	vim.fn.mkdir(project, "p")
	local made = vim.fn.executable("uv") == 1
		and vim.system({ "uv", "venv", "--no-python-downloads", project .. "/.venv" }):wait(60000).code == 0
	if made then
		local packages = vim.fn.has("win32") == 1 and project .. "/.venv/Lib/site-packages"
			or vim.fn.glob(project .. "/.venv/lib/python*/site-packages")
		vim.fn.mkdir(packages .. "/only_in_venv", "p")
		vim.fn.writefile({ "x: int = 1" }, packages .. "/only_in_venv/__init__.py")
		vim.fn.writefile({ "[project]", 'name = "t"', 'version = "0"' }, project .. "/pyproject.toml")
		vim.fn.writefile({ "import only_in_venv", "import not_installed_anywhere" }, project .. "/main.py")
		vim.cmd("edit " .. vim.fn.fnameescape(project .. "/main.py"))
		local buf = vim.api.nvim_get_current_buf()
		local function reported(name)
			return vim.iter(vim.diagnostic.get(buf)):any(function(d)
				return d.source == "Pyright" and d.message:find('"' .. name .. '" could not be resolved', 1, true) ~= nil
			end)
		end
		if not vim.wait(90000, function()
			return reported("not_installed_anywhere")
		end, 300) then
			fail("py/main.py: pyright did not report on the file")
		elseif reported("only_in_venv") then
			fail("py/main.py: pyright does not use the project's virtual environment")
		else
			say("ok   py/main.py   pyright uses the project's virtual environment")
		end
	else
		say("Python: no virtual environment could be made (uv and a Python are needed), not checked")
	end
end
-- PowerShell, where our copies are installed: pwsh can be there and still not start (on Ubuntu it stopped at once
-- without the system package libicu, and conform reported no error), so really format and attach.
local ps_tools = vim.tbl_filter(function(tool)
	return vim.tbl_contains({ "pwsh", "powershell-editor-services" }, tool.name) and tools.status(tool).own
end, tools.list)
if #ps_tools == 2 then
	local path = root .. "/a.ps1"
	vim.fn.writefile({ "if($true){", "Write-Output 1", "}\r" }, path) -- (mixed line ends, as Windows programs leave them)
	vim.cmd("edit " .. vim.fn.fnameescape(path))
	local buf = vim.api.nvim_get_current_buf()
	local attached = vim.wait(90000, function()
		local c = vim.lsp.get_clients({ bufnr = buf, name = "powershell_es" })[1]
		return c ~= nil and c.initialized == true
	end, 300)
	if attached then
		say("ok   a.ps1        lsp=powershell_es")
	else
		fail("a.ps1: language server powershell_es did not attach (does `pwsh` start?)")
	end
	pcall(require("conform").format, { bufnr = buf, async = false, lsp_format = "never" })
	local second = vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1]
	if second == "    Write-Output 1" then
		say("ok   formatting (conform + PSScriptAnalyzer)")
	else
		fail("formatting a.ps1: not formatted (does `pwsh` start?)")
	end
else
	say("PowerShell: not our copy here, not checked")
end

-- 5. Health checks: errors fail, warnings are listed.
-- Since Neovim 0.13 :checkhealth fills its page in the background and sets the filetype last: wait for that (reading it
-- at once found an empty page, so nothing was checked).
vim.cmd("checkhealth lazy alexander.tools vim.lsp nvim-treesitter")
local health_buf = vim.api.nvim_get_current_buf()
if not vim.wait(120000, function()
	return vim.bo[health_buf].filetype == "checkhealth"
end, 100) then
	fail("health: :checkhealth did not finish")
end
local health = vim.api.nvim_buf_get_lines(health_buf, 0, -1, false)
for _, section in ipairs({ "lazy", "alexander.tools", "vim.lsp", "nvim-treesitter" }) do
	if not vim.iter(health):any(function(line)
		return vim.startswith(line, section .. ":")
	end) then
		fail("health: no report from " .. section)
	end
end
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
