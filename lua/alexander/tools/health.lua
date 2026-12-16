-- :checkhealth alexander.tools — what the config needs, what is installed, and how to install what's missing.
-- Fast and offline: nothing is run or downloaded. Newest versions are checked by :ToolsUpdate.
local M = {}

-- Programs the config uses but doesn't install (checked only). `hint` is shown when missing.
local external = {
	{ "git", "plugins, Neogit, gitsigns, LazyGit", "your package manager / https://git-scm.com" },
	{ "curl", "downloads (tools, Kulala, plugins)", "comes with macOS and Windows 10+; Linux: package manager" },
	{
		"rg",
		"live grep (<leader>fw), grug-far",
		"ripgrep: brew install ripgrep / apt install ripgrep / winget install BurntSushi.ripgrep.MSVC",
	},
	{ "fd", "find files (<leader>ff)", "brew install fd / apt install fd-find / winget install sharkdp.fd" },
	{
		"node",
		"Copilot, JavaScript tools",
		"https://nodejs.org (or nvm / brew install node / winget install OpenJS.NodeJS.LTS)",
	},
	{
		"tree-sitter",
		"building Treesitter parsers (≥ 0.26.1)",
		"npm i -g tree-sitter-cli / brew install tree-sitter-cli / cargo install tree-sitter-cli",
	},
	{
		"make",
		"Avante build, some parsers",
		"Xcode Command Line Tools (xcode-select --install) / build-essential / Visual Studio Build Tools",
	},
	{
		"cc",
		"compiling Treesitter parsers",
		"Xcode Command Line Tools / build-essential (gcc) / Visual Studio Build Tools",
		{ "gcc", "clang", "cl" },
	},
	{ "cargo", "Avante's native libraries, LuaSnip jsregexp", "https://rustup.rs" },
	{ "lazygit", "LazyGit (<leader>lg)", "brew install lazygit / https://github.com/jesseduffield/lazygit#installation" },
	{
		"magick",
		"pictures in Neovim (image.nvim)",
		"ImageMagick: brew install imagemagick / apt install imagemagick",
		not_on = "win", -- image.nvim doesn't support native Windows (plugins/image/init.lua)
	},
	{ "codex", "Codex CLI (CodeCompanion CLI mode)", "npm i -g @openai/codex" },
	{ "codex-acp", "Codex in Avante / CodeCompanion", "npm i -g @agentclientprotocol/codex-acp" },
	{ "claude", "Claude Code CLI", "https://claude.com/claude-code" },
	{ "claude-agent-acp", "Claude in Avante / CodeCompanion", "npm i -g @agentclientprotocol/claude-agent-acp" },
}

M.check = function()
	local h = vim.health
	local tools = require("alexander.tools")
	local os_name, arch, libc = tools.platform()

	h.start("Search path")
	h.info(
		("System: %s %s%s%s"):format(
			os_name,
			arch,
			libc and (" " .. libc) or "",
			(os_name == "darwin" and arch == "arm64") and (tools.rosetta() and " (Rosetta 2: yes)" or " (Rosetta 2: no)")
				or ""
		)
	)
	local path = vim.env.PATH or ""
	if path:find(tools.bin, 1, true) == 1 then
		h.ok("Order: ours (" .. vim.fn.fnamemodify(tools.bin, ":~") .. ") → Mason → system")
	else
		h.warn(
			"Our tools folder is not first in Neovim's search path",
			{ "require('alexander.tools').setup() must run at startup (lua/alexander/init.lua)" }
		)
	end

	h.start("Installers (needed to install tools)")
	for _, program in ipairs(tools.prerequisites()) do
		local found = vim.fn.exepath(program)
		if found ~= "" then
			h.ok(program .. ": " .. vim.fn.fnamemodify(found, ":~"))
		else
			h.warn(program .. ": not found", { "Install: " .. tools.hint(program) })
		end
	end

	h.start("Tools (install: :ToolsInstall [name], window: :Tools)")
	for _, tool in ipairs(tools.list) do
		local st = tools.status(tool)
		local where = tools.copies(st)
		if st.broken then
			-- Only a warning when no working copy is used instead (e.g. rustup's stand-in with ours installed is fine).
			local text = tool.name
				.. ": "
				.. vim.fn.fnamemodify(st.broken, ":~")
				.. " is on the search path but doesn't run (ignored)"
			if st.active then
				h.info(text .. "; Neovim uses " .. st.active)
			else
				h.warn(text)
			end
		end
		if st.active and st.active ~= "ours" and not tools.available(tool) then
			h.info(
				("%s: %s — Neovim uses %s (no build of our own is published for this system)"):format(
					tool.name,
					table.concat(where, ", "),
					st.active
				)
			)
		elseif st.active and st.active ~= "ours" then
			-- Every tool of the list should be our own copy; Mason / the system are only the fallback.
			h.warn(
				tool.name .. ": " .. table.concat(where, ", ") .. " — Neovim uses " .. st.active .. ", not our own copy",
				{ ":ToolsInstall " .. tool.name }
			)
		elseif st.active then
			local text = tool.name .. ": " .. table.concat(where, ", ") .. " — Neovim uses " .. st.active
			if #where > 1 then
				h.info(text .. " (other copies unused)")
			else
				h.ok(text)
			end
		elseif not tools.available(tool) then
			h.info(tool.name .. ": not available on this system (no build published)")
		else
			h.warn(tool.name .. ": missing (" .. tool.purpose .. ")", { ":ToolsInstall " .. tool.name })
		end
	end

	h.start("Other programs the config uses (checked only, not installed by :ToolsInstall)")
	for _, item in ipairs(external) do
		local names = item[4] or { item[1] }
		local found
		for _, name in ipairs(names) do
			found = found or (vim.fn.exepath(name) ~= "" and vim.fn.exepath(name))
		end
		if item.not_on == os_name then
			h.info(item[1] .. ": not needed on this system — " .. item[2])
		elseif found then
			h.ok(item[1] .. ": " .. vim.fn.fnamemodify(found, ":~"))
		else
			h.warn(item[1] .. ": not found — " .. item[2], { "Install: " .. item[3] })
		end
	end
	-- Windows on ARM: Avante's source build (aws-lc) needs clang-cl, which Visual Studio installs outside the search path.
	if os_name == "win" and arch == "arm64" then
		local clang_cl = vim.fn.exepath("clang-cl")
		if clang_cl == "" then
			local vswhere = (vim.env["ProgramFiles(x86)"] or "C:\\Program Files (x86)")
				.. "\\Microsoft Visual Studio\\Installer\\vswhere.exe"
			if vim.fn.executable(vswhere) == 1 then
				local res = vim
					.system({ vswhere, "-latest", "-products", "*", "-find", "VC\\Tools\\Llvm\\**\\clang-cl.exe" }, { text = true })
					:wait()
				clang_cl = vim.split(vim.trim(res.stdout or ""), "\n")[1] or ""
			end
		end
		if clang_cl ~= "" then
			h.ok("clang-cl (Avante's build on Windows ARM): " .. clang_cl)
		else
			h.warn("clang-cl: not found — Avante's native parts can't be built on Windows ARM (aws-lc needs it)", {
				'Visual Studio Installer → Build Tools → Modify → Individual components: "C++ Clang Compiler for Windows"',
				"(winget: Microsoft.VisualStudio.Component.VC.Llvm.Clang), then :Lazy build avante.nvim",
			})
		end
	end
	h.info(
		"Also needed, can't be checked here: a Nerd Font in the terminal; logins for Copilot (:Copilot auth), Claude (claude auth login), ChatGPT (codex login); the Kulala license."
	)
end

return M
