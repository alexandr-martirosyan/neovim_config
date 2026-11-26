-- :checkhealth alexander.tools — what the config needs, what is installed, and how to install what's missing.
-- Fast and offline: nothing is run or downloaded. Newest versions are checked by :ToolsUpdate.
local M = {}

-- Programs the config uses but doesn't install (checked only). `hint` is shown when missing.
local external = {
	{ "git", "plugins, Neogit, gitsigns, LazyGit", "your package manager / https://git-scm.com" },
	{ "curl", "downloads (tools, Kulala, plugins)", "comes with macOS and Windows 10+; Linux: package manager" },
	{ "rg", "live grep (<leader>fw), grug-far", "ripgrep: brew install ripgrep / apt install ripgrep / winget install BurntSushi.ripgrep.MSVC" },
	{ "fd", "find files (<leader>ff)", "brew install fd / apt install fd-find / winget install sharkdp.fd" },
	{ "node", "Copilot, JavaScript tools", "https://nodejs.org (or nvm / brew install node / winget install OpenJS.NodeJS.LTS)" },
	{ "tree-sitter", "building Treesitter parsers (≥ 0.26.1)", "npm i -g tree-sitter-cli / brew install tree-sitter-cli / cargo install tree-sitter-cli" },
	{ "make", "Avante build, some parsers", "Xcode Command Line Tools (xcode-select --install) / build-essential / Visual Studio Build Tools" },
	{ "cc", "compiling Treesitter parsers", "Xcode Command Line Tools / build-essential (gcc) / Visual Studio Build Tools", { "gcc", "clang", "cl" } },
	{ "cargo", "Avante's native libraries, LuaSnip jsregexp", "https://rustup.rs" },
	{ "lazygit", "LazyGit (<leader>lg)", "brew install lazygit / https://github.com/jesseduffield/lazygit#installation" },
	{ "magick", "pictures in Neovim (image.nvim)", "ImageMagick: brew install imagemagick / apt install imagemagick" },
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
	h.info(("System: %s %s%s%s"):format(os_name, arch, libc and (" " .. libc) or "", (os_name == "darwin" and arch == "arm64")
		and (tools.rosetta() and " (Rosetta 2: yes)" or " (Rosetta 2: no)") or ""))
	local path = vim.env.PATH or ""
	if path:find(tools.bin, 1, true) == 1 then
		h.ok("Order: ours (" .. vim.fn.fnamemodify(tools.bin, ":~") .. ") → Mason → system")
	else
		h.warn("Our tools folder is not first in Neovim's search path", { "require('alexander.tools').setup() must run at startup (lua/alexander/init.lua)" })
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
		local where = {}
		if st.own then
			where[#where + 1] = ("ours %s (%s)"):format(st.own.version, st.own.source)
		end
		if st.mason then
			where[#where + 1] = "Mason" .. (st.mason.version and (" " .. st.mason.version) or "")
		end
		if st.system then
			where[#where + 1] = "system " .. vim.fn.fnamemodify(st.system, ":~")
		end
		if st.broken then
			h.warn(tool.name .. ": " .. vim.fn.fnamemodify(st.broken, ":~") .. " is on the search path but doesn't run (ignored)")
		end
		if st.active then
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
		if found then
			h.ok(item[1] .. ": " .. vim.fn.fnamemodify(found, ":~"))
		else
			h.warn(item[1] .. ": not found — " .. item[2], { "Install: " .. item[3] })
		end
	end
	h.info("Also needed, can't be checked here: a Nerd Font in the terminal; logins for Copilot (:Copilot auth), Claude (claude auth login), ChatGPT (codex login); the Kulala license.")
end

return M
