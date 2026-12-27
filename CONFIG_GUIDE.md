# Neovim config guide

A complete description of this Neovim configuration: what it contains, how the code is organised,
every shortcut and where it is defined, every plugin and what it does here, and what lives outside
the repository. It is a reference for people and AI assistants working on this config.

> **Snapshot.** Fully checked against commit `3abb37c` (2026-10-12), then updated with every later
> change, up to and including CHANGELOG section 42 (2026-12-27). Verified by reading every file and by inspecting a running
> Neovim (loaded plugins, real key mappings, buffer-local LSP/Kulala mappings).
>
> **Freshness check.** Compare the last commit that changed this file with the last commit that
> changed the code, and look for uncommitted code changes:
>
> ```bash
> git log -1 --format='%h %cd' -- CONFIG_GUIDE.md
> git log -1 --format='%h %cd' -- init.lua lua
> git status --short -- init.lua lua
> ```
>
> If the code has newer commits or uncommitted changes, this guide may be partly outdated; recheck
> the affected parts in the code when it matters.

Related files: `AGENTS.md` (the owner's rules for changes: structure, plugin style, tests, docs), `STATUS.md`
(current state, what is waiting for the owner, open ideas),
`CHANGELOG.md` (history in plain language), `MIGRATION_NOTES.md` (technical history),
`TMUX_PLAN.md` (tmux setup, finished; § Final state), `AVANTE_BUILTIN_LOGINS.md` (Avante's own subscription
logins and auto-suggestions — not enabled, notes for a decision), `README.md` (short overview).

---

## 1. Overview

| Item                  | Value                                                                                                                                                                                                                                            |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Owner / platform      | Alexandr Martirosyan, macOS, iTerm2 (Option key sends `Esc+`), Fira Code Nerd Font                                                                                                                                                               |
| Repository            | `github.com/alexandr-martirosyan/neovim_config`, single branch `main`                                                                                                                                                                            |
| Neovim                | 0.13.0 managed by **bob** (`~/.local/share/bob`); 0.12.7 kept for rollback (`bob use 0.12.7`)                                                                                                                                                    |
| Plugin manager        | lazy.nvim; 82 plugins incl. lazy.nvim: 70 enabled, 11 disabled, 1 conditional (image.nvim, on in iTerm2)                                                                                                                                         |
| Leader / local leader | `<Space>` / `\`                                                                                                                                                                                                                                  |
| Colorscheme           | catppuccin **macchiato**                                                                                                                                                                                                                         |
| Completion            | blink.cmp 1.x (+ LuaSnip, Copilot, lazydev, dadbod, Avante sources)                                                                                                                                                                              |
| Pickers               | Telescope (fzf-native, frecency, ui-select)                                                                                                                                                                                                      |
| Files                 | neo-tree (sidebar), Oil (floating, `-`), Harpoon                                                                                                                                                                                                 |
| LSP                   | Neovim built-in `vim.lsp` + nvim-lspconfig configs; tools from the config's own installer (`lua/alexander/tools`), Mason as second source                                                                                                        |
| Format / lint         | Conform (manual only, `<leader>fm`), nvim-lint (automatic)                                                                                                                                                                                       |
| Syntax                | nvim-treesitter **main** branch, every parser installed                                                                                                                                                                                          |
| Git                   | gitsigns, Neogit (+ diffview+), LazyGit, Telescope git pickers                                                                                                                                                                                   |
| AI                    | Avante (Codex or Claude via ACP, ChatGPT login), CodeCompanion (chat: Claude/Codex via ACP; inline/cmd/background: local AI → Copilot Free → off), Copilot completions; local AI servers (oMLX/vLLM, llama.cpp, LM Studio) detected when running |
| Other tools           | Kulala (HTTP client), vim-dadbod-ui (databases), toggleterm, grug-far, auto-session, image.nvim                                                                                                                                                  |
| UI                    | lualine (global statusline + winbar), Barbar tabs (owner's fork), Noice, which-key, alpha start screen                                                                                                                                           |

---

## 2. Repository layout

```
~/.config/nvim/
├── init.lua                      -- sets local user = "alexander"; require(user)
├── lua/
│   ├── alexander/
│   │   ├── init.lua              -- vim.loader.enable(); loads configs in order (section 3)
│   │   ├── configs/              -- core editor setup (no plugins)
│   │   │   ├── options.lua               options, leader keys, filetypes
│   │   │   ├── autocmds.lua              highlights, big-file protection, startup cleanup, cd
│   │   │   ├── diagnostics-commands.lua  vim.diagnostic.config + 2 commands
│   │   │   ├── mappings.lua              core key mappings
│   │   │   └── lazy.lua                  lazy.nvim bootstrap + settings
│   │   ├── tools/                -- own tool installer: init.lua (entry, commands), list.lua (recipes), sources/ (npm, pypi, github), operations, status, platform, launchers, window, health, util
│   │   ├── util/json.lua         -- reading/writing JSON files, shared by the tool installer and local AI
│   │   └── plugins/              -- one folder per plugin (or group), see below
│   └── other-user/.gitkeep       -- placeholder: another user folder can be selected in init.lua
├── lazy-lock.json                -- exact plugin commits (tracked)
├── kulala-demo.http              -- Kulala example requests (public httpbin/jsonplaceholder demos)
├── typos.toml                    -- typos-lsp: allows the word "noice"
├── .stylua.toml                  -- Lua formatting: tabs, width 2, 120 columns, double quotes, always parens
├── .prettierrc.json, .prettierignore -- Markdown/JSON/YAML formatting: 120 columns; lazy-lock.json is left to lazy
├── .github/                      -- tests: unit-test/ (offline unit tests, coverage, break test), startup-test/, snapshot/,
│                                    config-test/, tools-test/; workflows/ (GitHub test machines)
├── .gitignore                    -- build artefacts, .DS_Store, .nvimlog/nvim.log, local-ai.json (lazy-lock.json is tracked)
├── local-ai.example.json         -- format of the local AI host list (your own: local-ai.json, git-ignored)
├── AGENTS.md, CLAUDE.md          -- rules for AI assistants (CLAUDE.md only imports AGENTS.md)
├── STATUS.md                     -- current state, waiting items, open ideas
└── CONFIG_GUIDE.md, CHANGELOG.md, MIGRATION_NOTES.md, README.md, TMUX_PLAN.md, AVANTE_BUILTIN_LOGINS.md
```

### Plugin folder pattern

- `lazy.lua` calls `require("lazy").setup({ { import = "alexander.plugins" } })`. lazy imports every
  `lua/alexander/plugins/<folder>/init.lua` (one level deep). Deeper files are plain modules required
  by those `init.lua` files.
- Usual pattern: `<folder>/init.lua` returns the lazy spec(s) (repo, version/branch, load trigger,
  dependencies); `<folder>/<plugin>.lua` returns a module `M` with `M.opts`, `M.config`, `M.keys`,
  `M.init`, `M.cmd` that the spec references.
- A shared dependency has its own folder with its own spec (e.g. `plenary/`, `nui/`,
  `nvim-web-devicons/`, `nvim-notify/`); every consumer lists it in `dependencies`.
- Folders that group several specs or differ from the pattern:

| Folder                                    | Contents                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ai/`                                     | `init.lua` = specs for avante.nvim, codecompanion.nvim, render-markdown.nvim, img-clip.nvim; `avante/avante.lua`, `avante/file_reference.lua` (shared helper), `avante/build-windows.ps1` (Windows build), `codecompanion/codecompanion.lua`, `local_ai/` (local AI servers for Avante and CodeCompanion; plain modules, not specs — see 7.16)                                                                                                                                                 |
| `blink-cmp/`                              | blink.cmp + blink.compat specs; `blink-cmp.lua` = all completion options                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `colorschemes/`                           | catppuccin spec with options inline (no separate module)                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `comments/`                               | ts-comments.nvim + Comment.nvim specs; `ts-comments.lua`, `comment-nvim.lua`                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `copilot/`                                | copilot.lua and blink-copilot specs + one module each                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| `diagnostics/`                            | `init.lua` = specs for nvim-lint, conform, mason, nvim-lspconfig, mason-lspconfig. Here `conform/init.lua` and `nvim-lint/init.lua` are **option modules** (not specs). `conform/formatters/*.lua` = per-formatter overrides (auto-loaded). `lsp/lspconfig/init.lua` = LspAttach mappings + capabilities; `lsp/lspconfig/<server>.lua` = per-server settings; `lsp/mason/init.lua` + `settings.lua` = Mason tools and approved server list; `lsp/mason-lspconfig/init.lua` = server activation |
| `lazytools/`                              | lazygit.nvim spec; `lazygit.lua`; `lazydocker.lua` (its spec is commented out)                                                                                                                                                                                                                                                                                                                                                                                                                 |
| `neo-tree/`                               | spec; `neo-tree.lua` (opts/keys/init); `keep-layout.lua` (window proportion keeper)                                                                                                                                                                                                                                                                                                                                                                                                            |
| `LuaSnip/`, `nvim-autopairs/`, `lspkind/` | specs (+ `LuaSnip.lua`, `nvim-autopairs.lua` modules); moved out of the removed `nvim-cmp/` folder (2026-12-14)                                                                                                                                                                                                                                                                                                                                                                                |
| `startup/`                                | alpha-nvim spec; `alpha.lua`                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `telescope/`                              | telescope-fzf-native, telescope.nvim, telescope-frecency specs; `telescope.lua`                                                                                                                                                                                                                                                                                                                                                                                                                |
| `vim-dadbod-ui/`                          | vim-dadbod-ui spec with vim-dadbod and vim-dadbod-completion as dependencies                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `illuminate/`                             | spec table returned directly (not wrapped in a list)                                                                                                                                                                                                                                                                                                                                                                                                                                           |

---

## 3. Startup sequence

1. `init.lua` → `require("alexander")`.
2. `lua/alexander/init.lua`: `vim.loader.enable()`, then in order `configs.options`, `configs.autocmds`,
   `configs.diagnostics-commands`, `configs.mappings`, `configs.lazy`.
3. lazy.nvim runs every spec's `init` immediately:
   - mini.icons: `package.preload["nvim-web-devicons"]` → any `require("nvim-web-devicons")` gets mini.icons' mock.
   - barbar: `vim.g.barbar_auto_setup = false`.
   - neo-tree: when started as `nvim <folder>` (exactly one argument that is a directory) it `require`s
     neo-tree at once so its folder takeover happens during startup.
   - avante: FileType `Avante` autocmd that maps `gR` (section 6.5).
   - vim-dadbod-ui: `db_ui_use_nerd_fonts = 1`, `db_ui_save_location = stdpath("data")/db_ui`.
   - auto-session: sets `sessionoptions` (section 7.17).
4. Start plugins (`lazy = false`): catppuccin (priority 1000, applies `catppuccin-macchiato`), lualine,
   barbar, nvim-treesitter, auto-session, smart-splits (+ backend-tmux).
5. `VimEnter`: alpha start screen (only when Neovim starts without file arguments; alpha also skips
   when `-c` is in `v:argv`), auto-session restore, and the config's `cd <folder>` for a folder argument.
6. `VeryLazy`: neo-tree, noice (+ nvim-notify), which-key, Comment.nvim, ts-comments, nvim-surround,
   scope.nvim, window-picker.
7. Events and triggers for the rest: see the "Load" column in section 5.

Measured 2026-12-14 (Mac, real terminal, after `VeryLazy`): plain `nvim` (start screen) loads 23 plugins in about
74 ms: Comment.nvim, alpha-nvim, auto-session, backend-tmux, barbar, catppuccin, gitsigns (barbar's dependency),
lualine, mini.icons, neo-tree, noice, nui, nvim-notify, nvim-surround, nvim-treesitter, nvim-web-devicons, plenary,
scope, smart-splits, ts-comments, which-key, window-picker (+ lazy itself); image.nvim comes with neo-tree in a
supported terminal. Telescope (with its extensions and Trouble) loads on first use; nvim-dap only when something uses it. Opening or creating a
file loads indent-blankline, nvim-ufo, vim-illuminate, todo-comments and the LSP stack (lspconfig, mason,
mason-lspconfig, nvim-lint, lazydev, treesitter-context, blink.cmp as lspconfig's dependency); entering Insert mode
loads the rest of completion (LuaSnip, friendly-snippets, lspkind, blink.compat, copilot.lua, nvim-autopairs).
`nvim file.lua` ≈ 151 ms, `nvim .` ≈ 90 ms. `.github/startup-test/run.lua` checks this (section 10).

---

## 4. Core settings (`lua/alexander/configs/`)

### 4.1 `options.lua`

| Setting                        | Value / effect                                                                                                          |
| ------------------------------ | ----------------------------------------------------------------------------------------------------------------------- |
| `mapleader` / `maplocalleader` | `" "` / `"\\"` (set before plugins load)                                                                                |
| `termguicolors`                | true                                                                                                                    |
| `laststatus`                   | 3 (one global statusline)                                                                                               |
| `showmode`                     | false (mode shown by lualine; Noice routes mode messages such as "recording @q" to notifications)                       |
| `clipboard`                    | `unnamedplus` (system clipboard); WSL: `g:clipboard = "win32yank"` (straight to Windows; xclip via WSLg was unreliable) |
| `cursorline` / `cursorlineopt` | true / `number` (only the line number is highlighted)                                                                   |
| Indent                         | `expandtab`, `shiftwidth=2`, `tabstop=2`, `softtabstop=2`, `smartindent`                                                |
| `fillchars`                    | `eob=" "`; thick separators `vert=┃ horiz=━ horizup=┻ horizdown=┳ vertleft=┫ vertright=┣ verthoriz=╋`                   |
| Search                         | `ignorecase`, `smartcase`                                                                                               |
| `mouse`                        | `a`                                                                                                                     |
| Numbers                        | `number`, `relativenumber`, `numberwidth=2`, `ruler=false`                                                              |
| `shortmess`                    | `+sI` (no intro screen, no "search hit BOTTOM")                                                                         |
| `signcolumn`                   | `yes`                                                                                                                   |
| Splits                         | `splitbelow`, `splitright`, `equalalways=false` (closing a window doesn't resize all others)                            |
| `timeoutlen`                   | 400 ms                                                                                                                  |
| `undofile`                     | true (persistent undo)                                                                                                  |
| `updatetime`                   | 250 ms                                                                                                                  |
| `whichwrap`                    | `+<>[]hl` (h/l and arrows move across line ends)                                                                        |
| `exrc` + `secure`              | project-local config files allowed (Neovim asks to `:trust` them), unsafe commands blocked                              |
| Providers                      | node, python3, perl, ruby providers disabled                                                                            |
| Filetypes                      | `*.circom` → `circom`, `*.http` → `http`                                                                                |
| `wrap`                         | false                                                                                                                   |
| `pumheight`                    | 12                                                                                                                      |
| `foldopen`                     | `hor` removed (moving left/right doesn't open folds)                                                                    |
| Commented out                  | spelling (`spelllang`, `spell`), Mason bin PATH snippet (NvChad)                                                        |

Fold options are set by nvim-ufo's config (section 7.10): `foldcolumn=1`, `foldlevel=99`,
`foldlevelstart=99`, `foldenable`.

### 4.2 `lazy.lua`

- `defaults = { lazy = true, version = false }`: every plugin is lazy unless its spec says otherwise;
  plugins without a `version`/`branch` follow their default branch (latest commit).
- `checker = { enabled = true, notify = false }`: lazy checks for plugin updates in the background
  (hourly) without a notification; `:Lazy` shows available updates.
- `git = { timeout = 900 }`: lazy stops git and build processes after this many seconds (default 120,
  too short for Avante's cargo build; 15 min leaves room for slower machines).
- `install.colorscheme = { "habamax" }` (only used while installing on a fresh machine).
- `rocks.enabled = false` (was `hererocks = true`, kept as a comment): no plugin needs a Lua rock — image.nvim's
  `magick` rock is unused with `processor = "magick_cli"` — and hererocks would compile Lua 5.1 + luarocks on
  every new machine (and `:checkhealth lazy` reported it missing on fresh machines).
- `performance.rtp.disabled_plugins`: 2html_plugin, tohtml, getscript(+Plugin), gzip, logipat, netrw,
  netrwPlugin, netrwSettings, netrwFileHandlers, matchit, tar(+Plugin), rrhelper, spellfile_plugin,
  vimball(+Plugin), zip(+Plugin), tutor, rplugin, syntax, synmenu, optwin, compiler, bugreport, ftplugin.
  Observed effect: netrw and matchit are off; filetype detection/plugins/indent and `syntax on` still work.
- Bootstraps lazy.nvim from `stable` if missing.

### 4.3 `diagnostics-commands.lua`

- `vim.diagnostic.config`: `severity_sort`, virtual text with a Nerd Font prefix (U+F445), sign icons
  (Nerd Font: error U+F0159, warn U+F071, info U+F02FC, hint U+F0335), underline, float border `single`.
- Commands: `:DiagnosticsToggleVirtualText` (inline messages on/off), `:DiagnosticsToggle`
  (all diagnostics on/off).

### 4.4 `autocmds.lua` (augroup `AlexanderEditor`)

| Autocmd                                            | What it does                                                                                                                                                                                                                                                                                  |
| -------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `BufEnter`                                         | removes `c`, `r`, `o` from `formatoptions` (comments don't continue on new lines)                                                                                                                                                                                                             |
| `ColorScheme` (+ at load)                          | highlights: `WinSeparator` and `NeoTreeWinSeparator` fg `#6e738d` (visible grey); `LualineMessagePill`; `CmpItemKindCopilot` and `BlinkCmpKindCopilot` green `#6CC644`                                                                                                                        |
| `BufEnter` (only after `nvim <folder>`, runs once) | when the first real file is entered, deletes leftover hidden, unnamed, unmodified, empty, listed normal buffers (neo-tree's folder-takeover placeholder); waits past the folder's own buffer; removes itself afterwards                                                                       |
| `vim.filetype.add` pattern `.*` (priority max)     | **big-file protection**: a file over 1.5 MB, or with average line length over 1000 (minified), gets filetype `bigfile`                                                                                                                                                                        |
| `FileType bigfile`                                 | warning notification; `foldmethod=manual`, `conceallevel=0`; detaches nvim-ufo; disables indent-blankline for the buffer; sets `syntax` to the real filetype (plain Vim syntax colours only); pauses vim-illuminate. Treesitter, LSP and linters have nothing for `bigfile`, so they stay off |
| `LspAttach`                                        | detaches any language server from `bigfile` buffers (servers that attach to all filetypes, e.g. typos_lsp)                                                                                                                                                                                    |
| `VimEnter`                                         | if the first argument is a directory, `cd` into it                                                                                                                                                                                                                                            |

### 4.5 `mappings.lua`

All mappings are listed in section 6. Commented-out mappings (kept intentionally) are listed in 6.8.

### 4.6 Autocmds defined elsewhere

| Group                          | Where                                                           | Purpose                                                 |
| ------------------------------ | --------------------------------------------------------------- | ------------------------------------------------------- |
| `AlexanderLspAttach`           | `diagnostics/lsp/lspconfig/init.lua`                            | per-buffer LSP mappings, code lens, semantic tokens off |
| `AlexanderTreesitter`          | `nvim-treesitter/nvim-treesitter.lua`                           | starts Treesitter highlighting/indent per FileType      |
| `AlexanderNeoTreeKeepLayout`   | `neo-tree/keep-layout.lua`                                      | `WinClosed`: handles closing the tree with `:q`         |
| `AlexanderAvanteFileReference` | `ai/avante/avante.lua`                                          | `gR` in Avante buffers                                  |
| `FocusDisable`                 | `focus/focus.lua` (runs when the module is required at startup) | marks windows/buffers that focus.nvim must ignore       |
| `lint`                         | `diagnostics/nvim-lint/init.lua`                                | runs linters on read/new/write/InsertLeave              |

### 4.7 User commands defined by this config

`:DiagnosticsToggle`, `:DiagnosticsToggleVirtualText` (diagnostics-commands.lua),
`:Tools`, `:ToolsInstall [name…]`, `:ToolsInstallMissing`, `:ToolsUpdate [name…]`, `:ToolsUninstall name…`, `:ToolsLog`
(`lua/alexander/tools`, see 7.26; `:MasonInstallAll`/`:MasonReinstallAll` are commented out), `:LocalAI` (pick the local AI tool for `auto_local`; `configs/mappings.lua`,
code in `ai/local_ai/`). All other commands come from plugins.

---

## 5. Plugins

Version column: `branch=` / `version=` as set in the spec; "default" = default branch, latest commit
(lazy `defaults.version = false`). Rule (owner, Dec 2026: always the newest): no pin unless the plugin's own docs
ask for one; every remaining pin has the comment "Pinned because the docs ask for it. On every update: check for a
newer major version (or branch) and migrate." Exception: if docs say "use releases" but the last release is stale
while the main branch is actively fixed, follow main (applied to telescope, telescope-frecency, lazydev). Exact
installed commits: `lazy-lock.json`.

### 5.1 Enabled

| Plugin (repo)                                       | Load                                                                                     | Version                               | Config                              | Role in this config                                                                                                     |
| --------------------------------------------------- | ---------------------------------------------------------------------------------------- | ------------------------------------- | ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| lazy.nvim (folke)                                   | —                                                                                        | stable bootstrap                      | `configs/lazy.lua`                  | plugin manager                                                                                                          |
| catppuccin (catppuccin/nvim)                        | start, priority 1000                                                                     | default                               | `colorschemes/init.lua`             | macchiato theme, pinned integrations, dim inactive windows                                                              |
| lualine.nvim                                        | start                                                                                    | default                               | `lualine/`                          | global statusline + per-window winbar                                                                                   |
| barbar.nvim (owner's fork)                          | start                                                                                    | local dir or `commit=3aa77e1b…`       | `barbar/`                           | buffer tabs (slanted), offset for neo-tree                                                                              |
| nvim-treesitter                                     | start                                                                                    | `branch=main`                         | `nvim-treesitter/`                  | parsers (all), highlighting, indent                                                                                     |
| auto-session                                        | start                                                                                    | default                               | `auto-session/`                     | per-folder sessions                                                                                                     |
| smart-splits.nvim (+ backend-tmux)                  | start (must not be lazy)                                                                 | `^3.0.0` (backend: default)           | `smart-splits/`                     | `Ctrl+h/j/k/l` / `Ctrl+Shift+h/j/k/l` across Neovim splits and tmux panes                                               |
| alpha-nvim                                          | VimEnter                                                                                 | default                               | `startup/`                          | start screen                                                                                                            |
| mini.icons                                          | dependency                                                                               | `*`                                   | `mini-icons/`                       | icon provider; mocks nvim-web-devicons                                                                                  |
| nvim-web-devicons                                   | dependency                                                                               | default                               | `nvim-web-devicons/`                | declared dependency; replaced by mini.icons' mock                                                                       |
| plenary.nvim                                        | dependency                                                                               | default                               | `plenary/`                          | Lua library for many plugins                                                                                            |
| nui.nvim                                            | dependency                                                                               | default                               | `nui/`                              | UI library (neo-tree, noice, avante)                                                                                    |
| nvim-notify                                         | dependency of noice                                                                      | default                               | `nvim-notify/`                      | notification popups                                                                                                     |
| noice.nvim                                          | VeryLazy                                                                                 | default                               | `noice/`                            | cmdline popup, messages, LSP docs rendering                                                                             |
| which-key.nvim                                      | VeryLazy + keys                                                                          | default                               | `which-key/`                        | key hints                                                                                                               |
| neo-tree.nvim                                       | VeryLazy, `:Neotree`, keys (early for `nvim <dir>`)                                      | `branch=v3.x`                         | `neo-tree/`                         | file tree sidebar                                                                                                       |
| window-picker (s1n7ax/nvim-window-picker)           | VeryLazy                                                                                 | `2.*`                                 | `nvim-window-picker/`               | pick a window (neo-tree `W`)                                                                                            |
| scope.nvim                                          | VeryLazy                                                                                 | default                               | `scope/`                            | tab-local buffer lists                                                                                                  |
| Comment.nvim                                        | VeryLazy                                                                                 | default                               | `comments/`                         | `gcc`, `gbc`, `gco`/`gcO`/`gcA`                                                                                         |
| ts-comments.nvim                                    | VeryLazy (Neovim ≥ 0.10)                                                                 | default                               | `comments/`                         | correct comment strings per Treesitter language                                                                         |
| nvim-surround                                       | VeryLazy                                                                                 | default (pin optional per docs)       | `nvim-surround/`                    | add/change/delete surrounding pairs                                                                                     |
| gitsigns.nvim                                       | file opened/created (BufReadPost, BufNewFile) + keys                                     | default                               | `gitsigns/`                         | git signs, hunk actions, blame                                                                                          |
| nvim-ufo (+ promise-async)                          | file opened/created (BufReadPost, BufNewFile) + keys                                     | default                               | `nvim-ufo/`                         | folds from Treesitter/indent                                                                                            |
| vim-illuminate                                      | file opened/created (BufReadPost, BufNewFile) + keys                                     | default                               | `illuminate/`                       | highlight/jump word references                                                                                          |
| indent-blankline.nvim (`main="ibl"`)                | file opened/created (BufReadPost, BufNewFile)                                            | default                               | `indent-blankline/`                 | indent guides (defaults)                                                                                                |
| todo-comments.nvim                                  | file opened/created (BufReadPost, BufNewFile) + keys                                     | default                               | `todo-comments/`                    | highlight/search TODO etc.                                                                                              |
| focus.nvim                                          | WinEnter, `:FocusEnable/Toggle`                                                          | default                               | `focus/`                            | auto-resize; **globally disabled** (`vim.g.focus_disable = true`)                                                       |
| telescope.nvim                                      | `:Telescope`, keys                                                                       | `version=false`                       | `telescope/`                        | pickers                                                                                                                 |
| telescope-fzf-native.nvim                           | dependency (`build=make`)                                                                | default                               | `telescope/`                        | fast fuzzy sorter; loaded with `pcall` — where it isn't built (no make, e.g. Windows ARM) Telescope uses its own sorter |
| telescope-ui-select.nvim                            | dependency                                                                               | default                               | `telescope/`                        | `vim.ui.select` as Telescope dropdown                                                                                   |
| telescope-frecency.nvim                             | dependency                                                                               | `version=false`                       | `telescope/`                        | `<leader>fr` frequency/recency file list                                                                                |
| trouble.nvim                                        | LspAttach, `:Trouble`, keys                                                              | default                               | `trouble/`                          | diagnostics/symbols/quickfix lists; statusline symbols                                                                  |
| harpoon (`branch=harpoon2`)                         | keys                                                                                     | `harpoon2`                            | `harpoon/`                          | marked files list                                                                                                       |
| oil.nvim                                            | `:Oil`, `-`                                                                              | default                               | `oil/`                              | edit directories as buffers (floating)                                                                                  |
| toggleterm.nvim                                     | `:ToggleTerm`, `:TermSelect`, keys                                                       | `*`                                   | `toggleterm/`                       | terminals                                                                                                               |
| grug-far.nvim                                       | `:GrugFar`, `:GrugFarWithin`, keys                                                       | default                               | `grug-far/`                         | project find & replace                                                                                                  |
| nvim-treesitter-textobjects                         | keys                                                                                     | `branch=main`                         | `nvim-treesitter-textobjects/`      | `af`/`if`… text objects, `]f`/`[f`                                                                                      |
| nvim-treesitter-context                             | BufReadPost/BufNewFile + key                                                             | default                               | `nvim-treesitter-context/`          | pinned function/class header                                                                                            |
| blink.cmp                                           | InsertEnter                                                                              | `1.*`                                 | `blink-cmp/`                        | completion engine                                                                                                       |
| blink.compat                                        | dependency                                                                               | `*` (newest release)                  | `blink-cmp/`                        | nvim-cmp source API for blink (Avante sources)                                                                          |
| blink-copilot                                       | used by blink's copilot source                                                           | default                               | `copilot/`                          | Copilot items in the blink menu                                                                                         |
| copilot.lua                                         | InsertEnter, `:Copilot`                                                                  | default                               | `copilot/`                          | Copilot client (its own suggestion/panel UIs off)                                                                       |
| LuaSnip (+ friendly-snippets)                       | dependency of blink                                                                      | `v2.*`, `build=make install_jsregexp` | `LuaSnip/LuaSnip.lua`               | snippets engine                                                                                                         |
| lspkind.nvim                                        | dependency of blink                                                                      | default                               | `lspkind/init.lua`                  | kind icons in the menu                                                                                                  |
| nvim-autopairs                                      | InsertEnter                                                                              | default                               | `nvim-autopairs/nvim-autopairs.lua` | auto-close brackets/quotes                                                                                              |
| lazydev.nvim                                        | ft=lua                                                                                   | `version=false`                       | `lazydev/`                          | Neovim Lua API types + completion for config code                                                                       |
| nvim-lspconfig                                      | BufReadPre/BufNewFile                                                                    | default                               | `diagnostics/lsp/lspconfig/`        | server configs (`vim.lsp.config`)                                                                                       |
| mason.nvim                                          | `:Mason*` commands                                                                       | default                               | `diagnostics/lsp/mason/`            | installs LSP servers/formatters/linters                                                                                 |
| mason-lspconfig.nvim                                | BufReadPre/BufNewFile                                                                    | default                               | `diagnostics/lsp/mason-lspconfig/`  | enables the approved installed servers                                                                                  |
| conform.nvim                                        | `:ConformInfo`, `<leader>fm`                                                             | default                               | `diagnostics/conform/`              | formatting (manual)                                                                                                     |
| nvim-lint                                           | BufReadPre/BufNewFile + key                                                              | default                               | `diagnostics/nvim-lint/`            | linters                                                                                                                 |
| neogit (+ diffview-plus.nvim, `version="*"`)        | `:Neogit`, key                                                                           | default                               | `neogit/`                           | Magit-style git UI                                                                                                      |
| lazygit.nvim                                        | `:LazyGit*`, keys                                                                        | default                               | `lazytools/`                        | LazyGit in a float; Telescope extension                                                                                 |
| kulala.nvim (dont-be-evil-company)                  | ft=http/rest, SessionLoadPost, keys                                                      | default                               | `kulala/`                           | HTTP client for `.http` files                                                                                           |
| vim-dadbod-ui (+ vim-dadbod, vim-dadbod-completion) | `:DBUI*`, key; completion on ft=sql/mysql/plsql                                          | default                               | `vim-dadbod-ui/`                    | database UI + SQL completion                                                                                            |
| avante.nvim (+ mega.cmdparse, mega.logging)         | commands, keys                                                                           | `version=false`, `build=make`         | `ai/avante/`                        | AI assistant sidebar                                                                                                    |
| codecompanion.nvim                                  | commands, keys                                                                           | `^20.0.0`                             | `ai/codecompanion/`                 | AI chat/inline/CLI                                                                                                      |
| render-markdown.nvim                                | ft=markdown/codecompanion/Avante                                                         | default                               | `ai/init.lua`                       | renders Markdown in those buffers                                                                                       |
| img-clip.nvim                                       | dependency of avante                                                                     | default                               | `ai/init.lua`                       | paste images into AI chats                                                                                              |
| image.nvim                                          | conditional (terminal); BufReadPre of png/jpg/jpeg/gif/webp/avif; dependency of neo-tree | default                               | `image/init.lua`                    | images inside Neovim                                                                                                    |
| fzf-lua                                             | **off** (`cond = false`, installed; neogit dependency)                                   | default                               | (none, `TODO`)                      | installed, not configured, not used (Neogit uses Telescope)                                                             |
| mcphub.nvim                                         | **off** (`cond = false`, installed; codecompanion dependency)                            | default                               | (none, `TODO`)                      | installed, not configured                                                                                               |
| nvim-dap                                            | **off** (`cond = false`, installed; own spec `nvim-dap/`)                                | default                               | (none, `TODO`)                      | installed, no adapters/keys configured                                                                                  |

### 5.2 Disabled (kept configured)

Removed on the owner's request (2026-12-14): nvim-cmp, cmp-buffer, cmp-cmdline, cmp-nvim-lsp, cmp-nvim-lua, cmp-path,
cmp_luasnip, copilot-cmp (replaced by blink.cmp / blink-copilot); backup with restore notes in
`~/nvim-backups/2026-12-14-nvim-cmp/`. Also switched off (installed, not configured): fzf-lua, mcphub.nvim, nvim-dap.

| Plugin                               | How disabled            | Why / replacement                                                                                                                             |
| ------------------------------------ | ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| nvim-dbee                            | `cond = false`          | replaced by vim-dadbod-ui (its key `<leader>db` is now dadbod's)                                                                              |
| colorful-winsep.nvim (`branch=main`) | `cond = false`          | **TEMPORARY** dimming trial (catppuccin `dim_inactive` instead); do not remove                                                                |
| winshift.nvim                        | `cond = false`          | unused; **not installed** (it was `enabled = false`; `cond = false` does not install a missing plugin either, it only keeps an installed one) |
| image.nvim                           | `cond = backend ~= nil` | only loads in a supported terminal (section 7.19)                                                                                             |

To re-enable a `cond = false` plugin, set `cond = true` (or remove the line).

### 5.3 Removed on the owner's request

CopilotChat.nvim, copilot-lsp, popup.nvim, bufferline.nvim, luafilesystem, mini.pick,
telescope-media-files. lazydocker.nvim was never active (its spec is commented out in
`lazytools/init.lua`).

---

## 6. Key mappings

Notation: `<leader>` = Space, `<localleader>` = `\`, `<A-x>`/`<M-x>` = Alt/Option+x, `<C-S-x>` =
Ctrl+Shift+x. Modes: n = Normal, x = Visual (all Visual modes, not Select), o = operator-pending,
i = Insert, s = Select (snippet placeholders), t = Terminal. Visual mappings deliberately use `x`, not
`v`, so they don't fire while typing in a snippet placeholder.

Built-in help for keys: `<leader>?` (buffer-local keys via which-key), `<leader>wK` (all keys),
`<leader>wk` (which-key for a typed prefix; Esc/empty does nothing). Keys marked "(lazy)" load their plugin on first press.

### 6.1 Leader mappings

**Buffers (Barbar)** — `barbar/barbar.lua`

| Key                                      | Mode | Action                                                                |
| ---------------------------------------- | ---- | --------------------------------------------------------------------- |
| `<leader>x`                              | n    | close current buffer (`BufferClose`)                                  |
| `<leader>bp`                             | n    | pin/unpin buffer                                                      |
| `<leader>ba`                             | n    | close all buffers except current or pinned                            |
| `<leader>bv`                             | n    | close all buffers except visible                                      |
| `<leader>bb` / `bn` / `bd` / `bl` / `bw` | n    | order buffers by number / name / directory / language / window number |

**Code / Trouble** — `trouble/trouble.lua`, `telescope/telescope.lua`

| Key          | Mode | Action                                            |
| ------------ | ---- | ------------------------------------------------- |
| `<leader>cs` | n    | Trouble: document symbols (no focus)              |
| `<leader>cl` | n    | Trouble: LSP definitions/references… (right side) |
| `<leader>cm` | n    | Telescope: git commits                            |
| `<leader>zx` | n    | Trouble: all diagnostics                          |
| `<leader>zX` | n    | Trouble: current buffer diagnostics               |
| `<leader>zL` | n    | Trouble: location list                            |
| `<leader>zQ` | n    | Trouble: quickfix list                            |

**Diagnostics / database** — `configs/mappings.lua`, `vim-dadbod-ui/vim-dadbod-ui.lua`

| Key          | Mode | Action                                    |
| ------------ | ---- | ----------------------------------------- |
| `<leader>dh` | n    | diagnostic float for the current line     |
| `<leader>ds` | n    | diagnostics → location list               |
| `<leader>dt` | n    | toggle inline diagnostics (virtual text)  |
| `<leader>db` | n    | toggle database UI (`:DBUIToggle`) (lazy) |

**Files / search** — `telescope/telescope.lua` unless noted

| Key          | Mode | Action                                                                                                |
| ------------ | ---- | ----------------------------------------------------------------------------------------------------- |
| `<leader>ff` | n    | find files                                                                                            |
| `<leader>fa` | n    | find all files (hidden, ignored, follow symlinks)                                                     |
| `<leader>fw` | n    | live grep                                                                                             |
| `<leader>fz` | n    | fuzzy find in current buffer                                                                          |
| `<leader>fb` | n    | open buffers                                                                                          |
| `<leader>fo` | n    | recent files (latest first)                                                                           |
| `<leader>fr` | n    | recent files by frecency (frequent + recent)                                                          |
| `<leader>fh` | n    | help tags                                                                                             |
| `<leader>ma` | n    | marks                                                                                                 |
| `<leader>gt` | n    | git status (changed files)                                                                            |
| `<leader>ft` | n    | TODO/FIX/… comments in project (`todo-comments/`)                                                     |
| `<leader>fp` | n    | Harpoon files in Telescope (`harpoon/`) (lazy)                                                        |
| `<leader>fg` | n    | Telescope LazyGit repos (`lazytools/lazygit.lua`) (lazy)                                              |
| `<leader>fm` | n    | format file with Conform (`diagnostics/conform/init.lua`) (lazy)                                      |
| `<leader>fs` | n    | grug-far: find & replace in project, prefilled with word under cursor (lazy)                          |
| `<leader>fs` | x    | grug-far with the selection (lazy)                                                                    |
| `<leader>fS` | n    | grug-far limited to the current file; refuses non-file buffers; spaces in the path are escaped (lazy) |
| `<leader>e`  | n    | focus neo-tree (`neo-tree/neo-tree.lua`)                                                              |

**Git hunks (gitsigns)** — `gitsigns/gitsigns.lua`

| Key          | Mode  | Action                                         |
| ------------ | ----- | ---------------------------------------------- |
| `<leader>gs` | n / x | stage hunk / stage selected lines              |
| `<leader>gr` | n / x | reset hunk / reset selected lines              |
| `<leader>gS` | n     | stage buffer                                   |
| `<leader>gu` | n     | undo stage hunk                                |
| `<leader>gR` | n     | reset buffer                                   |
| `<leader>gp` | n     | preview hunk                                   |
| `<leader>gb` | n     | blame line (full)                              |
| `<leader>gd` | n     | diff against index                             |
| `<leader>gD` | n     | diff against the commit before HEAD (`~`)      |
| `<leader>tb` | n     | toggle current-line blame                      |
| `<leader>td` | n     | toggle showing deleted lines                   |
| `<leader>ng` | n     | Neogit (`neogit/`) (lazy)                      |
| `<leader>lg` | n     | LazyGit float (`lazytools/lazygit.lua`) (lazy) |

**AI: Avante (`<leader>ia…`)** — `ai/avante/avante.lua` (all lazy)

| Key           | Mode  | Action                                                                                                                                             |
| ------------- | ----- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| `<leader>iaa` | n / x | ask / ask about selection                                                                                                                          |
| `<leader>iae` | x     | edit selection                                                                                                                                     |
| `<leader>iac` | n     | chat                                                                                                                                               |
| `<leader>ian` | n, x  | new ask (fresh question, current file/selection)                                                                                                   |
| `<leader>iaN` | n     | new chat                                                                                                                                           |
| `<leader>iat` | n     | toggle sidebar (`:Avante toggle`)                                                                                                                  |
| `<leader>iaf` | n     | focus sidebar                                                                                                                                      |
| `<leader>iar` | n     | refresh                                                                                                                                            |
| `<leader>ias` | n     | stop request                                                                                                                                       |
| `<leader>iah` | n     | history (`:Avante resume`; only the current provider's chats)                                                                                      |
| `<leader>iam` | n     | models (always a fresh list; local AI: only loaded models)                                                                                         |
| `<leader>iaM` | n     | ACP models (`:Avante acp models`)                                                                                                                  |
| `<leader>iao` | n     | ACP mode                                                                                                                                           |
| `<leader>iap` | n     | switch provider                                                                                                                                    |
| `<leader>iaR` | n     | repo map                                                                                                                                           |
| `<leader>iaz` | n     | zen mode                                                                                                                                           |
| `<leader>iad` | n     | toggle debug                                                                                                                                       |
| `<leader>iaC` | n     | toggle selection                                                                                                                                   |
| `<leader>iaS` | n     | toggle suggestion                                                                                                                                  |
| `<leader>iaB` | n     | add all open buffers                                                                                                                               |
| `<leader>iaF` | n     | add the current buffer to the open Avante sidebar's files, or remove it if it is already there (Avante's toggle; warns when the sidebar is closed) |

**AI: CodeCompanion (`<leader>ic…`)** — `ai/codecompanion/codecompanion.lua` (all lazy)

| Key           | Mode | Action                                                      |
| ------------- | ---- | ----------------------------------------------------------- |
| `<leader>ica` | n, x | actions palette                                             |
| `<leader>icc` | n, x | toggle chat                                                 |
| `<leader>icg` | x    | add selection to chat                                       |
| `<leader>icx` | n, x | toggle CLI (Codex in a terminal)                            |
| `<leader>icp` | n, x | prompt the CLI                                              |
| `<leader>ics` | n, x | send current context (`#{this}`) to the CLI                 |
| `<leader>icd` | n    | send diagnostics to the CLI and submit "Can you fix these?" |

**AI: local servers** — `configs/mappings.lua` (code in `ai/local_ai/`): `<leader>il` / `:LocalAI` lists oMLX/vLLM,
llama.cpp and LM Studio with ✓ running (model) / ✗ not running, and pins one for `auto_local` (or back to automatic).
`:LocalAI host` picks or adds hosts (servers on other computers, from git-ignored `local-ai.json`), `:LocalAI status`,
`:LocalAI key` (see 7.16 Local AI).

**Harpoon (`<leader>j…`)** — `harpoon/harpoon.lua` (lazy): `<leader>ja` add file, `<leader>jj` quick menu.

**Lines / numbers / LSP / lint** — `configs/mappings.lua` unless noted

| Key                       | Mode | Action                                                                   |
| ------------------------- | ---- | ------------------------------------------------------------------------ |
| `<leader>ln`              | n    | toggle line numbers                                                      |
| `<leader>lr`              | n    | toggle relative numbers                                                  |
| `<leader>ll`              | n    | run linters now (`diagnostics/nvim-lint/init.lua`)                       |
| `<leader>lc`              | n    | toggle code lens (buffer-local, only when the server supports code lens) |
| `<leader>o` / `<leader>O` | n    | new empty line below / above without entering Insert mode                |

**Splits** — `configs/mappings.lua`

| Key          | Mode | Action                                                 |
| ------------ | ---- | ------------------------------------------------------ |
| `<leader>ss` | n    | vertical split of the current window                   |
| `<leader>sd` | n    | horizontal split of the current window                 |
| `<leader>sS` | n    | full-height split on the far right (`botright vsplit`) |
| `<leader>sD` | n    | full-width split at the bottom (`botright split`)      |
| `<leader>sh` | n    | LSP signature help (buffer-local, LSP buffers)         |

**Toggles / terminals / which-key**

| Key                        | Mode | Action                                                       | Defined in                     |
| -------------------------- | ---- | ------------------------------------------------------------ | ------------------------------ |
| `<leader>tc`               | n    | set max lines of pinned context (prompt; 0 = no limit)       | `nvim-treesitter-context/…lua` |
| `<leader>pt`               | n    | select a terminal (`:TermSelect`) (lazy)                     | `toggleterm/toggleterm.lua`    |
| `<leader>wK`               | n    | which-key: all keymaps                                       | `which-key/which-key.lua`      |
| `<leader>wk`               | n    | which-key: prompt for a prefix (Esc or empty input: nothing) | `which-key/which-key.lua`      |
| `<leader>?`                | n    | which-key: buffer-local keymaps                              | `which-key/which-key.lua`      |
| `<leader>wa` / `wr` / `wl` | n    | LSP workspace folder add / remove / list (buffer-local)      | `lspconfig/init.lua`           |

**HTTP (Kulala, `<leader>R…`)** — `kulala/kulala.lua` + Kulala defaults (prefix `<leader>R`)

| Key                 | Mode | Scope             | Action                             |
| ------------------- | ---- | ----------------- | ---------------------------------- |
| `<leader>Rs`        | n, x | global (config)   | send request under cursor          |
| `<leader>Ra`        | n, x | global (config)   | send all requests                  |
| `<leader>Rb`        | n    | global (default)  | open scratchpad                    |
| `<leader>Ro`        | n    | global (default)  | open Kulala                        |
| `<leader>Rr`        | n    | global (default)  | replay last request                |
| `<leader>Rq`        | n    | http/rest buffers | close Kulala window                |
| `<leader>Rc` / `RC` | n    | http/rest         | copy as cURL / paste from cURL     |
| `<leader>Ri`        | n    | http/rest         | inspect current request            |
| `<leader>Rj`        | n    | http/rest         | cookies jar                        |
| `<leader>Re`        | n    | http/rest         | select environment                 |
| `<leader>Ru`        | n    | http/rest         | manage auth config                 |
| `<leader>Rg`        | n    | http/rest         | download GraphQL schema            |
| `<leader>Rn` / `Rp` | n    | http/rest         | next / previous request            |
| `<leader>Rf`        | n    | http/rest         | find request                       |
| `<leader>Rt`        | n    | http/rest         | toggle headers/body                |
| `<leader>RS`        | n    | http/rest         | show stats                         |
| `<leader>Rx` / `RX` | n    | http/rest         | clear globals / clear cached files |
| `<CR>`              | n, x | http/rest         | send request under cursor          |

Before Kulala has loaded only `<leader>Rs`, `<leader>Ra`, `<leader>Rb` exist as loading stubs.

### 6.2 Non-leader mappings (normal / visual / terminal)

| Key                                     | Mode    | Action                                                                                                                                     | Defined in                         |
| --------------------------------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------- |
| `<C-h>` `<C-j>` `<C-k>` `<C-l>`         | n, x    | move to the split left / down / up / right; at Neovim's edge continue into the tmux pane there (smart-splits; at the far edge wrap around) | `smart-splits/smart-splits.lua`    |
| `<C-S-h>` `<C-S-j>` `<C-S-k>` `<C-S-l>` | n       | move the split border left / down / up / right by 1 (count multiplies); resizes tmux panes too                                             | `smart-splits/smart-splits.lua`    |
| `<A-j>` / `<A-k>`                       | n, x    | move line / selection down / up (re-indents)                                                                                               | `configs/mappings.lua`             |
| `<` / `>`                               | x       | indent left / right and keep the selection                                                                                                 | `configs/mappings.lua`             |
| `<Esc>`                                 | n       | clear search highlight and extra cursors (0.13 multicursor; `gQ` restores them)                                                            | `configs/mappings.lua`             |
| `<C-x>`                                 | t       | leave terminal mode                                                                                                                        | `configs/mappings.lua`             |
| `H` / `L`                               | n       | previous / next buffer tab (replaces built-in screen top/bottom)                                                                           | `barbar/barbar.lua`                |
| `<A-,>` / `<A-.>`                       | n       | move buffer tab left / right                                                                                                               | `barbar/barbar.lua`                |
| `<A-0>`                                 | n       | go to last buffer tab                                                                                                                      | `barbar/barbar.lua`                |
| `<A-S-p>`                               | n       | buffer pick mode (press the letter shown on a tab)                                                                                         | `barbar/barbar.lua`                |
| `<A-n>` / `<A-p>`                       | n       | next / previous occurrence of the word under the cursor                                                                                    | `illuminate/vim-illuminate.lua`    |
| `<A-i>`                                 | x, o    | (vim-illuminate default) select the highlighted reference as a text object                                                                 | plugin default                     |
| `<C-S-P>` / `<C-S-N>`                   | n       | Harpoon previous / next file (lazy)                                                                                                        | `harpoon/harpoon.lua`              |
| `<C-n>`                                 | n       | toggle neo-tree                                                                                                                            | `neo-tree/neo-tree.lua`            |
| `-`                                     | n       | Oil in a float (parent directory) (lazy)                                                                                                   | `oil/oil.lua`                      |
| `]c` / `[c`                             | n       | next / previous git hunk (in diff mode: built-in `]c`/`[c`)                                                                                | `gitsigns/gitsigns.lua`            |
| `ih`                                    | o, x    | select git hunk                                                                                                                            | `gitsigns/gitsigns.lua`            |
| `]t` / `[t`                             | n       | next / previous TODO comment                                                                                                               | `todo-comments/todo-comments.lua`  |
| `]f` / `[f`                             | n, x, o | next / previous function start (adds to jumplist)                                                                                          | `nvim-treesitter-textobjects/…lua` |
| `]F` / `[F`                             | n, x, o | next / previous function end                                                                                                               | same                               |
| `af` / `if`                             | x, o    | a function (whole lines) / inside function                                                                                                 | same                               |
| `ac` / `ic`                             | x, o    | a class (whole lines) / inside class                                                                                                       | same                               |
| `aa` / `ia`                             | x, o    | an argument (with comma) / inside argument                                                                                                 | same                               |
| `al` / `il`                             | x, o    | a loop / inside loop                                                                                                                       | same                               |
| `zR` / `zM`                             | n       | open / close all folds (ufo)                                                                                                               | `nvim-ufo/nvim-ufo.lua`            |
| `<A-v>`                                 | n, t    | terminal 1, vertical (41% width)                                                                                                           | `toggleterm/toggleterm.lua`        |
| `<A-h>`                                 | n, t    | terminal 1, horizontal (15 lines)                                                                                                          | same                               |
| `<A-i>`                                 | n, t    | terminal 1, floating (curved border)                                                                                                       | same                               |
| `<A-t>`                                 | n, t    | terminal 1, in a tab                                                                                                                       | same                               |
| `<A-1>` / `<A-2>`                       | n, t    | terminal 2 / 3 in a tab, hiding other open terminals                                                                                       | same                               |

Text objects combine with operators: `vaf` select function, `dif` delete body, `cia` change argument,
`yac` copy class. Select uses lookahead (works when the cursor is before the object on the line).

### 6.3 LSP buffer-local mappings (set on `LspAttach`, `diagnostics/lsp/lspconfig/init.lua`)

| Key                                        | Action                                                                                     |
| ------------------------------------------ | ------------------------------------------------------------------------------------------ |
| `gd`                                       | go to definition                                                                           |
| `gD`                                       | go to declaration                                                                          |
| `gh`                                       | hover (rendered by Noice)                                                                  |
| `<leader>sh`                               | signature help                                                                             |
| `<leader>wa` / `<leader>wr` / `<leader>wl` | workspace folders add / remove / list                                                      |
| `<leader>lc`                               | toggle code lens (only if the server supports it; code lens is enabled automatically then) |

### 6.4 Neovim built-ins this config relies on (0.12; multicursor: 0.13)

| Key                                           | Mode    | Action                                                                                            |
| --------------------------------------------- | ------- | ------------------------------------------------------------------------------------------------- |
| `Q`                                           | n, x    | add/remove an extra cursor; on a selection: one per line (no longer replays a macro)              |
| `zq{motion}`                                  | n, x    | extra cursor at every target, e.g. `zq*` = every match of the word                                |
| `q=` / `gQ`                                   | n       | extra cursors follow movements on/off / restore the last cursors (clear: `<Esc>`)                 |
| `grr`                                         | n       | references                                                                                        |
| `grn`                                         | n       | rename                                                                                            |
| `gra`                                         | n, x    | code action                                                                                       |
| `gri`                                         | n       | implementation                                                                                    |
| `grt`                                         | n       | type definition                                                                                   |
| `grx`                                         | n       | run code lens on the current line                                                                 |
| `gO`                                          | n       | document symbols                                                                                  |
| `K`                                           | n       | hover (buffer-local when LSP attached)                                                            |
| `<C-]>`                                       | n       | definition via `tagfunc` (1 s timeout; first lookup in a session can fail with E433, retry works) |
| `<C-s>`                                       | i, s    | signature help                                                                                    |
| `]d` / `[d`, `]D` / `[D`                      | n       | next / previous / last / first diagnostic                                                         |
| `<C-w>d`                                      | n       | diagnostic float                                                                                  |
| `gc` / `gcc`                                  | n, x, o | comment toggle (also Comment.nvim)                                                                |
| `an` / `in`, `]n` / `[n`, `]N` / `[N`         | x, o    | Treesitter node selection: parent / child, next / previous node, sibling                          |
| `]q` `[q` `]b` `[b` `]l` `[l` `]a` `[a` `]t`… | n       | quickfix / buffer / loclist / arglist navigation (`]t`/`[t` are overridden by todo-comments)      |
| `[<Space>` / `]<Space>`                       | n       | add empty line above / below                                                                      |
| `gx`                                          | n, x    | open path/URL with the system handler                                                             |
| `<Tab>` / `<S-Tab>`                           | i, s    | `vim.snippet` jump (blink/LuaSnip mappings take over in Insert mode once blink loads)             |
| `Y`                                           | n       | `y$`                                                                                              |

Overridden built-ins: `H`/`L` (Barbar), `<C-n>` (neo-tree), `]t`/`[t` (todo-comments), `]c`/`[c`
(gitsigns outside diff mode), `-` (Oil), `zR`/`zM` (ufo versions), `<Esc>` in Normal (adds `:noh` and clearing multicursors).

### 6.5 Plugin default keys that are active

- **Completion (blink.cmp, Insert mode; preset `none`, only these):** `<Tab>` accept selected/first item
  when the menu is open, else expand/jump LuaSnip snippet, else normal Tab (also works in Select mode
  inside placeholders); `<S-Tab>` jump back in a snippet; `<C-n>`/`<C-p>` next/previous item;
  `<C-Space>` open menu; `<C-e>` close; `<C-f>`/`<C-d>` scroll documentation down/up.
- **nvim-surround:** `ys{motion}{char}` add (`ysiw"`), `yss` line, `yS`/`ySS` on new lines, `ds{char}`
  delete, `cs{old}{new}` change, `cS` change onto new lines, Visual `S{char}` / `gS`, Insert `<C-g>s` /
  `<C-g>S`.
- **Comment.nvim:** `gcc` line, `gc{motion}`, `gbc` block, `gb{motion}`, `gco` / `gcO` / `gcA` comment
  below / above / end of line; Visual `gc` / `gb`.
- **Telescope (inside pickers):** `<C-t>` send results to Trouble (Insert and Normal), `q` close
  (Normal); other Telescope defaults unchanged.
- **neo-tree window:** `w` and `l` disabled (noop), `W` open with window picker, `L` focus preview;
  other neo-tree defaults (`?` shows them).
- **Oil:** plugin defaults (`g?` help, `<CR>` open, `-` parent, `_` cwd, …).
- **grug-far panel (`<localleader>` = `\`):** `\r` replace, `\s` sync all edits back, `\l` sync line,
  `\q` results → quickfix, `\c` close, `\t` history, `\a` add to history, `\f` refresh, `\o` open
  location, `\i` preview, `\b` abort, `\w` show command, `\e` swap engine, `\x` swap replacement
  interpreter, `\j`/`\k` apply next/prev, `\n`/`\p` sync next/prev, `\v` sync file, `<Enter>` go to
  location, `<Up>`/`<Down>` open prev/next location, `<Tab>`/`<S-Tab>` next/prev input, `g?` help.
- **Kulala response window:** `<C-h>`/`<C-l>` previous/next tab (override window movement there),
  `H` headers, `B` body, `A` all, `V` verbose, `O` script output, `S` stats, `R` report, `F` filter,
  `]`/`[` next/previous response, `<CR>` jump to response, `X` clear history, `<S-CR>` send WebSocket
  message, `<C-c>` interrupt, `?` help, `g?` news, `|` toggle split/float, `q` close.
- **vim-dadbod-ui drawer:** `o`/`<CR>`/double-click open, `S` open in vertical split, `A` add
  connection, `d` delete, `r` rename, `R` redraw, `H` toggle details, `J`/`K` next/previous sibling,
  `<C-j>`/`<C-k>` last/first sibling, `<C-n>`/`<C-p>` child/parent node, `q` quit (these override
  window movement, neo-tree toggle and hover inside the drawer).
  **Query buffer:** `<leader>S` run query (Normal) or selection (Visual), `<leader>W` save query,
  `<leader>E` edit bind parameters. **Results buffer:** `<C-]>` jump to foreign key, `vic` yank cell,
  `yh` yank header, `<leader>R` toggle result layout.
- **SQL files (Vim's sql ftplugin):** `]]`/`[[`, `][`/`[]`, `]}`/`[{`, `]"`/`["` SQL block/comment
  motions; Insert `<C-c>{t,c,…}` omni-completion helpers, `<Left>`/`<Right>` drill out of / into tables
  in the omni menu.
- **Neogit:** popup key `l` disabled, `<leader>l` opens the log popup; other Neogit defaults.
- **Avante buffers:** `gR` opens the file reference under the cursor in a normal code window
  (`ai/avante/file_reference.lua`); other Avante sidebar keys are Avante defaults.
- **Start screen (alpha):** `e` new file, `f` find file, `r` recent (frecency), `o` recent (latest),
  `g` live grep, `s` restore session, `t` file tree, `n` Neogit, `l` LazyGit, `c` find in Neovim config,
  `L` Lazy, `m` Mason, `h` checkhealth, `q` quit.

### 6.6 Keys only defined for disabled plugins (inactive)

- nvim-dbee: `<leader>db` → `:Dbee` (`nvim-dbee/nvim-dbee.lua`).
- winshift: `<C-w><C-m>`, `<C-w>m` (WinShift), `<C-w>X` (swap) (`winshift/winshift.lua`).
- lazydocker: `<leader>ld` (`lazytools/lazydocker.lua`, spec commented out).

### 6.7 Overlaps worth knowing

- `<A-i>`: Normal/Terminal = floating terminal; Visual/operator-pending = illuminate text object.
- `<C-h>`/`<C-l>` (Kulala UI), `<C-j>`/`<C-k>`/`<C-n>`/`<C-p>`/`K` (dadbod drawer) are buffer-local
  overrides of the global keys.
- `<leader>R` is Kulala's prefix globally; in dadbod results buffers `<leader>R` toggles the layout.
- `<A-p>` was Barbar pin; now illuminate's previous reference (pin is `<leader>bp`).
- `<CR>` in `.http` files sends the request.

### 6.8 Commented-out / disabled mappings (kept on purpose)

| Mapping                                                                                | File                   | Reason                                                                                |
| -------------------------------------------------------------------------------------- | ---------------------- | ------------------------------------------------------------------------------------- |
| Insert `<C-b>`, `<C-e>` (line start/end)                                               | `configs/mappings.lua` | commented out (no reason noted in the file)                                           |
| Insert `<C-h/j/k/l>` cursor moves                                                      | same                   | restores built-in `<C-h>` backspace, `<C-j>` new line, `<C-k>` digraphs               |
| Visual `<A-j>`/`<A-k>` with mode `v`                                                   | same                   | duplicates the `x` versions                                                           |
| Visual `p` → `"_dP`                                                                    | same                   | built-in Visual `P` pastes without overwriting the register                           |
| Visual `J`/`K` move selection                                                          | same                   | restores built-in join lines / keyword lookup                                         |
| `gi`, `gr`, `<leader>rn`, `<leader>ca`, `<leader>D` LSP keys                           | `lspconfig/init.lua`   | replaced by built-ins `gri`, `grr`, `grn`, `gra`, `grt` (also restores built-in `gi`) |
| `<C-]>` → `vim.lsp.buf.definition`                                                     | `lspconfig/init.lua`   | owner keeps the built-in `<C-]>`                                                      |
| Barbar `<A-2>`…`<A-9>` BufferGoto                                                      | `barbar/barbar.lua`    | unused (`<A-1>`/`<A-2>` are terminals)                                                |
| `<C-h/j/k/l>` → `<C-w>h/j/k/l`, `<C-S-h/j/k/l>` → `:vertical resize ±1` / `:resize ±1` | `configs/mappings.lua` | moved to smart-splits (same keys, also work with tmux panes)                          |

---

## 7. Features in detail

### 7.1 Completion (blink.cmp) — `blink-cmp/blink-cmp.lua`

- Sources (default): `copilot` (blink-copilot, async), `lsp`, `snippets` (LuaSnip), `buffer`, `path`.
  Per filetype: `lua` adds `lazydev` (score +100); `sql`/`mysql`/`plsql` use `snippets`, `dadbod`,
  `buffer`; `AvanteInput` uses `avante_commands`, `avante_mentions`, `avante_shortcuts`;
  `AvantePromptInput` uses `avante_prompt_mentions` (all through blink.compat).
- `lsp.fallbacks = {}`: buffer words show together with LSP items (like the old nvim-cmp).
- Sorting: exact, score, kind (snippets first, plain text last), sort_text, shorter label first.
  Fuzzy matcher: Rust (blink 1.x prebuilt binary).
- Menu: rounded border, columns kind icon (lspkind; Copilot kind = U+F113), label + description, source
  icon (copilot U+F113, lsp U+EB50, snippets U+F0A6B, buffer U+F0094, path U+F024B). No scrollbar.
- Documentation auto-shows immediately (rounded border); ghost text on; auto brackets after accepting
  functions; first item preselected and auto-inserted while selecting.
- Command-line completion and blink's signature help are off. `opts_extend = { "sources.default" }` lets
  other specs append default sources.
- LSP capabilities for every server come from `blink.cmp.get_lsp_capabilities()`.

### 7.2 Snippets — `LuaSnip/LuaSnip.lua`

LuaSnip `v2.*` with jsregexp; `history = true` (snippets stay active after leaving Insert, Tab/S-Tab
resume), updates on TextChanged/TextChangedI. Loads VSCode (friendly-snippets), snipmate and Lua
snippets lazily, plus custom paths if `vim.g.vscode_snippets_path` / `snipmate_snippets_path` /
`lua_snippets_path` are set.

### 7.3 Copilot — `copilot/`

copilot.lua starts on InsertEnter; its own inline suggestion and panel are disabled; suggestions appear
only as blink menu items (blink-copilot). Login: `:Copilot auth`. Next-edit suggestions are not set up
(copilot-lsp removed; sidekick.nvim is the noted future option).

### 7.4 LSP — `diagnostics/lsp/`

- Activation: the approved list in `mason/settings.lua` `M.servers`: `lua_ls`, `solidity_ls_nomicfoundation`,
  `rust_analyzer`, `pyright`, `denols`, `eslint`, `tsc` (TypeScript 7's own server; `ts_ls` commented — it needs
  TypeScript ≤ 6), `typos_lsp`, `dockerls`, `tombi`, `powershell_es` (PowerShell Editor Services, run by pwsh;
  `lspconfig/powershell_es.lua` sets `bundle_path` to the installed tool). mason-lspconfig `automatic_enable` covers
  Mason-installed servers; `mason-lspconfig/init.lua` `M.enable_found()` enables every approved server whose program is
  found from any source (our tools, Mason, system) — also run after `:ToolsInstall`. A server whose start command
  nvim-lspconfig builds with a function names its program with `program = "…"` in its `lspconfig/<server>.lua`
  (powershell_es: `pwsh`), so it starts only where that program is installed. Another server: add it to `M.servers`. `M.disabled_servers` in `lspconfig/init.lua` can switch one off.
- Per-server overrides (`lsp/lspconfig/<server>.lua`, applied with `vim.lsp.config`):
  - `lua_ls`: global `vim`, `workspace.checkThirdParty = false` (lazydev provides libraries).
  - `rust_analyzer`: proc macros on, check command `clippy`.
  - `pyright`: uses the project's `.venv` or `venv` (the nearest one at or above the project, below the home folder) unless
    an environment is activated or `pythonPath` is set.
  - `typos_lsp`: root markers `typos.toml`, `_typos.toml`, `.typos.toml`, `pyproject.toml`,
    `Cargo.toml`, `.git`.
  - `denols`: upstream root detection, but skipped when a deeper Node project (lockfile) owns the file,
    so Deno and Node projects don't both attach.
  - `circom-lsp`: custom server, opt-in via `M.enable_circom = false` in `mason/settings.lua`.
- On attach: semantic tokens disabled (Treesitter colours win), buffer mappings (6.3), code lens enabled
  when supported, capabilities with `positionEncodings = { "utf-16" }`.
- Tools come from the config's own installer (7.26, list in `lua/alexander/tools/list.lua`). Mason stays for
  browsing and quick installs and is the second source: `PATH = "skip"` (the installer orders the search path),
  `M.ensure_installed` kept for reference, `:MasonInstallAll`/`:MasonReinstallAll` commented out. Mason UI:
  custom icons, 10 parallel installs.
- lazydev (Lua files): Neovim/plugin types, `vim.uv` types via luv, go-to-definition into the config's own
  modules (requires lazydev's main branch).
- Observed on a Lua file: clients `lua_ls` and `typos_lsp` attach.

### 7.5 Formatting — `diagnostics/conform/`

Manual only (`<leader>fm`; no format on save). `stop_after_first`, LSP fallback when no formatter. Every failure is shown
with the formatter's own message (`M.report`).
By filetype: lua → stylua; css/html/javascript/typescript/javascriptreact/typescriptreact/json/jsonc/markdown/yaml →
prettier (settings from the nearest `.prettierrc.json`; in this config folder 120 columns); python → black; rust →
rustfmt; http → kulala-fmt; toml → tombi; ps1 → `psscriptanalyzer` (`formatters/psscriptanalyzer.lua`: PSScriptAnalyzer's
`Invoke-Formatter` from the installed PowerShell Editor Services, run by pwsh; default settings, the same the PowerShell
language server uses; skipped while the tool isn't installed). `formatters/prettier.lua`
sets explicit Prettier parsers per filetype/extension. `:ConformInfo` shows status.

### 7.6 Linting — `diagnostics/nvim-lint/init.lua`

Runs on BufReadPost, BufNewFile, BufWritePost, InsertLeave (only normal, modifiable buffers):
solidity → solhint, dockerfile → hadolint, python → flake8 (eslint lines commented). `<leader>ll` runs
now. Rust linting comes from rust-analyzer's clippy check.

### 7.7 Diagnostics display

See 4.3. Toggles: `<leader>dt` (inline text), `:DiagnosticsToggle` (everything). Lists: `<leader>ds`
(loclist), Trouble `<leader>zx`/`zX`. Float: `<leader>dh` or `<C-w>d`.

### 7.8 Treesitter — `nvim-treesitter/`

Main branch (rewrite; no `ensure_installed`/module toggles). Build hook installs **all** parsers and updates
the installed ones nvim-treesitter still provides (skips Kulala's `kulala_http` and dropped languages). On interactive starts it also builds any missing parsers in the background, until one run
succeeds; then a stamp file `stdpath("state")/treesitter-install-all.done` (delete it to retry). A FileType
autocmd starts Treesitter highlighting for normal buffers (and for `Avante`, `codecompanion`,
`kulala_ui`, which are registered as Markdown) **only when the language has a `highlights` query**;
otherwise Vim's regex syntax stays on (e.g. tmux, prolog, muttrc, zathurarc, robots, norg: support
dropped by nvim-treesitter main, but old parsers remain in `lazy/nvim-treesitter/parser/`). It sets the
Treesitter `indentexpr` when an indents query exists. `jsonc` uses the `json` parser (mapping provided
by nvim-treesitter). The old master-branch parser folder `lazy/nvim-treesitter/parser/` is kept because
it holds old parsers. Kulala builds its own `kulala_http` parser into `stdpath("data")/site/parser`, where all
parsers live (320 files after the 2026-11-12 update; `cylc` was dropped upstream and removed).

### 7.9 Text objects and pinned context

- nvim-treesitter-textobjects (main branch): keys in 6.2; function/class selections are linewise;
  jumps are added to the jumplist (`<C-o>` returns).
- nvim-treesitter-context: max 3 lines, `trim_scope = "outer"` (keeps the innermost); `<leader>tc`
  changes the limit live.

### 7.10 Folding — `nvim-ufo/`

Provider Treesitter, then indent; none for `bigfile`. Fold column 1, everything open by default
(`foldlevel = 99`). `zR`/`zM` use ufo; other `z` fold keys are built-in.

### 7.11 Search and replace

- grug-far (ripgrep): `<leader>fs` / `<leader>fS` (6.1, panel keys 6.5). `/` and `:s` unchanged.
- Telescope live grep `<leader>fw`, buffer search `<leader>fz`.

### 7.12 Files and navigation

- **neo-tree** (`v3.x`): follows the current file (`follow_current_file`, folders collapse when
  leaving), libuv file watcher, `W` window picker, `L` preview. Opens immediately for `nvim <folder>`
  (takes over the folder buffer). Barbar offsets its tabs above the tree ("File Explorer").
- **keep-layout** (`neo-tree/keep-layout.lua`): when the left/right sidebar opens, all scalable windows
  shrink by the same factor; on close the exact previous widths come back, or, if windows were resized
  while the tree was open, the current proportions are scaled up. On close only the windows in the
  tree's own row get its space (a full-width split below is left alone). Floating windows,
  `winfixwidth` windows (e.g. AI sidebars) and neo-tree are not scaled; heights are never changed;
  closing with `:q` is handled via `WinClosed`.
- **Oil** (`-`): float with rounded border, padding 2, max 80% width/height, title = current directory;
  not the default file explorer.
- **Harpoon 2**: `<leader>ja` add, `<leader>jj` menu, `<leader>fp` Telescope list, `<C-S-P>`/`<C-S-N>`
  previous/next. Data in `stdpath("data")/harpoon`.
- **Telescope**: flex layout (horizontal when ≥ 160 columns, else vertical with preview below,
  mirrored), prompt on top, 87% × 80%; fzf sorter (smart case); frecency; ui-select dropdown is used
  for every `vim.ui.select` (Noice leaves it alone).
- **window-picker**: ignores neo-tree, notify, terminal and quickfix windows; auto-selects when only one
  candidate.

### 7.13 Buffers, tabs and windows

- **Barbar** (owner's fork with `filename_depth` option; `filename_depth = 1`): slanted preset,
  diagnostics icons for all severities, custom close-button icon (U+F467), `barbar_auto_setup = false`. Uses the local
  checkout `~/projects/lua/barbar.nvim` (branch `configurable-filename-depth`) when it exists;
  otherwise the GitHub fork at commit `3aa77e1b342e2e7bbdcd8f4966fd9ba984bfb665` (upstream merged; pushed).
- **scope.nvim**: each tab page has its own buffer list (Barbar shows the current tab's buffers).
- **Separators**: thick `┃━` lines in grey `#6e738d` between all windows, including next to neo-tree.
- **Dimming trial (TEMPORARY)**: catppuccin `dim_inactive = { enabled = true, shade = "dark",
percentage = 0.10 }` while colorful-winsep is `cond = false`. The owner said: keep for now, do not
  remove winsep.
- **focus.nvim**: loaded but auto-resizing is globally disabled (`vim.g.focus_disable = true`);
  `:FocusToggle` / `:FocusEnable` turns it on. When on, it ignores neo-tree, toggleterm and
  nofile/prompt/popup/terminal buffers.
- Splits: `splitright`, `splitbelow`, `equalalways = false`; keys in 6.1/6.2.
- **smart-splits** (`smart-splits/`): moves/resizes across Neovim splits and tmux panes. Inside tmux the
  backend sets the tmux pane option `@pane-is-vim`; `~/.tmux.conf` passes `C-h/j/k/l` and `C-S-H/J/K/L` to
  Neovim when it is set, otherwise moves/resizes tmux panes. Resize step 1, `at_edge = "wrap"`, no warning
  outside tmux (`warn_if_unusable = false`). Must not be lazy-loaded.

### 7.14 Terminals — `toggleterm/`

Terminal 1 can be vertical (41% of columns), horizontal (15 lines), floating (curved border, 61% wide
or 81% on narrow screens, 61% tall) or a tab; terminals 2 and 3 open in tabs and hide other open
terminals (`toggle_exclusive`). `<C-x>` leaves terminal mode. `<leader>pt` picks a terminal. Line
numbers are shown in terminals (`hide_numbers = false`).

### 7.15 Git

gitsigns (signs, hunks, blame, `ih`), Neogit (Telescope + diffview integrations — diffview is the maintained fork diffview-plus.nvim, fzf-lua/mini.pick
integrations off), diffview (via Neogit), LazyGit (`<leader>lg`, Telescope extension `<leader>fg`),
Telescope `<leader>gt` status / `<leader>cm` commits.

### 7.16 AI

- **Avante** (`version = false`, built with `make` — needs Rust/Cargo; Windows: `ai/avante/build-windows.ps1` → `Build.ps1 -BuildFromSource true` inside the
  Visual Studio developer environment (Enter-VsDevShell + VS's LLVM first on PATH) when `cargo` is installed, else the README's prebuilt download, which lags behind the code and (Dec 2026) lacks `avante_llm.dll` —
  after installing Rust run `:Lazy build avante.nvim`; Windows ARM also needs clang-cl, the Visual Studio Build Tools component
  "C++ Clang Compiler for Windows", for the aws-lc crate; `:checkhealth alexander.tools` checks it there): provider `codex` through ACP
  (`codex-acp -c web_search="live"`, auth `chat-gpt`, `NODE_NO_WARNINGS=1`), agentic mode, sidebar on
  the right (width 35; Avante wraps its window itself, `windows.wrap` was removed upstream and is commented
  out; ask window doesn't start in Insert), Telescope file selector and selector. Avante's build compiles six
  native libraries with cargo (incl. `avante_acp`, required for ACP since Nov 2026).
  Behaviour: automatic keymaps off (all keys defined in `avante.lua`), no auto suggestions, no auto-apply,
  minimal diffs, current file auto-added, tool permissions not auto-approved, inline confirmation buttons,
  follows agent locations. Built-in provider `openai` with `auth_type = "subscription"` (Avante's own ChatGPT
  login: `:Avante chatgpt login`, default model gpt-6-luna; Avante's own assistant, not an ACP agent; auto-suggestions
  stay off, see `AVANTE_BUILTIN_LOGINS.md`). Second ACP provider `claude-code` (`claude-agent-acp`, Claude Pro via the `claude` CLI
  login; switch with `<leader>iap`). History in `stdpath("data")/avante`. Local providers `omlx_vllm`, `llama_cpp`,
  `lm_studio`, `auto_local` from `ai/local_ai/` (see 7.16 Local AI; they inherit from `openai` but use Chat Completions,
  `use_response_api = false`, because `openai` itself now always uses the Responses API). History: `:Avante resume` shows
  the current provider's chats only; the last chat reopens on start. Commented templates for local servers
  (`local-openai`, `local-anthropic`) are still in `avante.lua`. `M.config` = setup + `local_ai.hook_avante()` + `M.fresh_model_lists()` (every model picker — `<leader>iam`,
  `:AvanteModels`, `/models` — fetches the list again, as `--no-cache`; local providers list only loaded models via
  `local_ai/avante.lua` `M.models`). **Both change Avante's default behaviour on purpose** (NOTE comments in the code say how to
  undo: comment out `M.fresh_model_lists()` / the `list_models` line). `gR` opens file references (shared helper `file_reference.lua`, also used by CodeCompanion's
  "go to file": finds the path in `[](…)`, `<…>`, backticks, quotes or words; resolves relative to cwd,
  project roots and open files; opens in an existing normal code window or a vertical split).
- **CodeCompanion** (`^20.0.0`; v20: openai adapter = Responses API, inline edits through the `edit_file` tool so it needs a tool-calling model, `/fetch` + fetch_webpage use `markitdown`, web_search uses DuckDuckGo): chat uses the ACP adapter `claude_code` (`claude-agent-acp`, Claude Pro via the
  `claude` CLI login; default adapter — the former `CLAUDE_CODE_OAUTH_TOKEN` override is commented out, fixed upstream
  in 20.0.1; `ga` in a chat switches to `codex`); inline/cmd/background use `auto_local`
  (they need a plain HTTP API, which the subscriptions don't include; ACP agents only work in the chat): a running
  local server, else Copilot Free, else CodeCompanion's own request error (see 7.16 Local AI); HTTP adapters `omlx_vllm`,
  `llama_cpp`, `lm_studio`, `auto_local` (`ga`; model read from the server by the adapter itself); ACP adapter `codex` (`codex-acp`, chat-gpt auth); CLI agents `codex`
  (default, `codex --no-alt-screen --search`) and `claude_code` (`claude`; `:CodeCompanionCLI agent=claude_code`).
  Log level ERROR. Commented templates for local servers (`local_openai` via `openai_compatible`, `local_anthropic`
  via `anthropic`) are still in `codecompanion.lua`. mcphub is a dependency awaiting configuration (`TODO`), switched off (`cond = false`) until then.
- **render-markdown**: Markdown rendering in `markdown`, `codecompanion`, `Avante` buffers. NOTE: one added callout,
  `thought` (`> [!THOUGHT]`, Avante's thinking), drawn as "Thought content 🤔" — the value Avante recommends; to undo,
  delete `callout` in `ai/init.lua`.
- **img-clip**: image paste into CodeCompanion (Markdown link, absolute path, no name prompt) and Avante
  (drag & drop in Insert mode, absolute path).

### 7.17 Sessions — `auto-session/`

`sessionoptions = buffers,curdir,help,tabpages,winsize,winpos` (no terminals, blank windows, folds or
per-window options). One session per working folder in `stdpath("data")/sessions`. Auto-save on quit,
auto-restore on start when Neovim is started without file arguments (`nvim` or `nvim <folder>`); with
file arguments nothing is restored or saved. Not used in `~`, `~/Downloads`, `/`. Not saved when only the
start screen (alpha) is open. Before saving, non-file windows (tree, terminals, AI panels) are closed.
If part of a restore fails, the rest continues; a real failure turns auto-save off for that run.
`session_lens.load_on_setup = false`: Telescope is not loaded at startup just to register `:Telescope session-lens`;
`:AutoSession search` opens the session picker (and loads Telescope then).
Commands: `:AutoSession save | restore | delete | search | disable`. Start screen `s` restores.

### 7.18 Database — `vim-dadbod-ui/`

`<leader>db` toggles the drawer; connections and saved queries in `stdpath("data")/db_ui`
(`connections.json` contains credentials; never print or commit it). Uses the database command-line
clients (`psql`, `mysql`, …). SQL completion (tables/columns) appears in the blink menu in
sql/mysql/plsql buffers. Keys in 6.5. nvim-dbee is disabled; its old data in `stdpath("data")/dbee` is
untouched.

### 7.19 Images — `image/init.lua`

Backend from the terminal: `kitty` protocol for kitty, Ghostty, WezTerm; `sixel` for iTerm2
(`TERM_PROGRAM=iTerm.app`, or `LC_TERMINAL=iTerm2` inside tmux) and Windows Terminal (`WT_SESSION`, incl. WSL); any other terminal → plugin
not loaded. Processor `magick_cli` (ImageMagick `magick` command). Loads when an image file is opened
(so `nvim picture.png` works) or with neo-tree. Used for opening image files and
neo-tree previews. Inside tmux (where `TERM_PROGRAM` is `tmux`) iTerm2 is recognised by `LC_TERMINAL`,
and Sixel images are sent to tmux unwrapped so **tmux draws them itself** (tmux 3.4+ built with Sixel; the
config replaces image.nvim's tmux passthrough wrapper `require("image/utils/tmux").escape` for the sixel
backend). `~/.tmux.conf` has `terminal-features …:sixel` and `allow-passthrough on`. Picture buffers
are read-only (`i` shows E21). Known limitation inside tmux (accepted by the owner): tmux drops a
picture when Neovim rewrites any cell in its area (popup closing, buffer switch, opening it after another
file) and image.nvim does not notice, so it stays gone until Neovim restarts. Yazi previews work in tmux.

#### Local AI — `ai/local_ai/`

Plain modules (not lazy specs), one job per file; `init.lua` is the only interface the rest of the config uses
(`avante_providers`, `hook_avante`, `codecompanion_adapter`, `pick`, `command`, `complete`):
`servers.lua` (the kinds of server, ports, addresses), `hosts.lua` (`local-ai.json`, the host choice, keys),
`models.lua` (asking a server which models are loaded — the only network access, `get_json` — and choosing server +
model), `avante.lua` (providers, model lists, the request hook), `codecompanion.lua` (adapters, Copilot fallback),
`menu.lua` (`:LocalAI` and its menus). Until 2026-12-14 all of this was one file, `ai/local_ai.lua`.

- Tools (named after the tool, default port): `omlx_vllm` :8000 (oMLX or vLLM),
  `llama_cpp` :8080 (llama.cpp `llama-server`; llamafile/llama-swap use the same port), `lm_studio` :1234; plus
  `auto_local` = the first running one, or the one pinned with `:LocalAI` / `<leader>il` (session only).
- **Where the servers are** (Dec 2026): this computer, plus hosts listed in `local-ai.json` in the config folder —
  git-ignored (host names, links and keys never reach the public repo) but copied with the config folder to the
  owner's other machines; no file → this computer only, so a fresh copy needs no settings. Format and examples:
  `local-ai.example.json` (committed). A host is `{ "name", "address" }` (every tool on its usual port there),
  `{ "name", "url", "tool" }` (one server behind a link; `tool` = `omlx_vllm` / `llama_cpp` / `lm_studio` so its
  loaded-model check is used and nothing gets loaded) or `{ "name", "urls": { <tool>: <url> } }`; optional `api_key`
  (stays in the local file, written with mode 0600) or `api_key_env` (name of an environment variable).
  Which host: **auto** (default: this computer, then each listed host in order; the first with a loaded model wins) or
  one picked with `:LocalAI host` (picker: auto / this computer / each host / add / edit) — each machine remembers its
  pick in `stdpath("state")/local-ai-host.json`. Commands: `:LocalAI host add <name> <address|link> [tool]`,
  `:LocalAI host remove <name>`, `:LocalAI host edit`, `:LocalAI host <auto|local|name>`, `:LocalAI status` (every
  host and tool, reachable / model), `:LocalAI key [host]` (key for this session only, typed hidden). Key order:
  session key > `api_key` > `api_key_env` > a dummy key. Keys reach curl via stdin (not visible in the process list);
  Avante gets them through the hook (it sets the provider's `parse_api_key`), CodeCompanion through `setup`
  (`env.api_key`). A host change applies at once, even inside an open chat. Other computers get a 3 s check limit.
  **Using the Mac's servers from another computer** (e.g. the Surface over Tailscale): the servers must listen beyond
  localhost — llama.cpp `llama-server --host <Mac's Tailscale IP or 0.0.0.0>`, vLLM `--host …`, LM Studio "Serve on
  Local Network", oMLX's host setting — and should check an API key then (oMLX: `auth.api_key` and turn off
  `skip_api_key_verification`; llama.cpp `--api-key`; vLLM `--api-key`; LM Studio's own key setting); put the key in
  the host's `api_key` or use `:LocalAI key`. Binding to the Tailscale address keeps the servers off other networks.
- Nothing is checked at startup. Each use asks the server (`curl`, 1 s limit (3 s remote); answer cached 5 s; cache cleared after a
  failed CodeCompanion request), so servers started/stopped while Neovim runs are picked up without a restart.
- Model: read from the server, never one that would have to be loaded. oMLX: only models its `/v1/models/status` marks
  `loaded: true` (its `/v1/models` lists every model on disk and loads on demand); vLLM (same port, no such endpoint):
  plain `/v1/models`. LM Studio: only models its `/api/v0/models` marks `loaded` (its `/v1/models` lists downloaded ones
  and would JIT-load them). llama.cpp: `/v1/models`. Running but none loaded → "<tool> is running but has no model
  loaded" (treated like not running). Helpers (oMLX draft models for speculative decoding, `is_helper`) and non-chat
  models (embedding, reranker, audio) are skipped; with several loaded chat models the most recently used one
  (oMLX `last_access`) is taken — choose another with `:LocalAI` (asks which model) or, in a CodeCompanion chat, `ga`. oMLX here listens on 127.0.0.1 with `skip_api_key_verification`, so the dummy key works (if that is turned
  off, oMLX would need its API key).
- Nothing usable running (no server, or no model loaded): no extra messages — the plugins behave as usual and the
  request fails with their own error (CodeCompanion "[Inline] Request failed … curl: (7)", Avante "HttpError … error
  sending request"); nothing breaks. The owner chose this over friendly pre-checks (option B, 2026-11-12).
- **Never makes a server load a model:** oMLX and LM Studio load any model a request names (oMLX may even evict
  another one; it has no setting to refuse). So right before **every** request the server is asked again (no cache):
  the current model is kept if still loaded, otherwise the loaded one is used; nothing loaded → nothing is sent.
- CodeCompanion inline / `:CodeCompanionCmd` / background use `auto_local`: local server → Copilot Free (login file in
  `~/.config/github-copilot`) → CodeCompanion's own error. The adapter's `handlers.setup` (run by CodeCompanion before
  each request) does the per-request check and sets `parameters.model`; nothing loaded → returns false
  ("Failed to setup adapter"). No hook.
- Avante: `<leader>iap` → a local provider (placeholder model `loaded-model`). The one hook (`avante.lua` `M.config` →
  `local_ai/avante.lua` `M.hook`) wraps `avante.libs.rig_client.start`, Avante's request step: it fills in the address and the
  loaded model and clears the inherited ChatGPT extras (`reasoning_effort`, 16k output limit); nothing loaded →
  `on_stop` error ("… has no model loaded"), nothing sent. Needed because Avante takes `model`/`endpoint` only as fixed
  strings (rig_client: "Provider model is not set"; oMLX's request schema requires `model`). If an Avante update
  removes `rig_client.start`, one warning and only local AI is affected.
- A request already running when the server is stopped ends with one CodeCompanion/Avante error; nothing retries.
- Tested with fake servers (no model loaded): plugin errors when nothing runs, Copilot fallback, oMLX/LM Studio
  loaded-only (helper/embedding/unloaded skipped, most recent chosen), auto switching between ports, `:LocalAI` pin,
  start/stop within one session.

### 7.20 HTTP client (Kulala) — `kulala/`

`.http`/`.rest` files (filetype `http`), also loads on SessionLoadPost. Send keys are Visual-only
(`x`), not Select. Backend Kulala Core (3.2.1 installed in `stdpath("data")/kulala.nvim/bin`; scripts: JavaScript only) needs a
license token stored outside the repo in `~/Library/Application Support/kulala-core/license-token`
(never commit it). Formatting `.http` uses kulala-fmt from npm (`@dont-be-evil-company/kulala-fmt`, 4.7.0; it downloads its own
kulala-core and is stricter: e.g. headers need `Name: value`) (Kulala's language server doesn't format).
lualine keeps Kulala's own winbar in its UI buffer. `kulala-demo.http` holds example requests.
Windows on ARM: Kulala publishes its core only as `windows-x86_64`, so `kulala.lua` (`M.config` →
`use_x64_core_on_windows_arm`) makes it download that build there (runs through Windows' x64 emulation; Kulala's
checksum check still applies); it steps aside once Kulala lists a native Windows ARM build. Also on Windows: `ca_bundle_on_windows()` points SSL_CERT_FILE /
CURL_CA_BUNDLE at Git for Windows' certificate bundle when unset (Kulala's core has no trusted certificates there).
Kulala keeps one kulala-core daemon running across Neovim sessions and reuses it; a daemon started before an
environment change keeps the old environment — stop it once (`kulala-core` process) after such a change. On a new machine Kulala asks
for the license token once before downloading its core (it waits for input — enter it in a normal Neovim window).

### 7.21 Start screen — `startup/alpha.lua`

alpha dashboard theme with the buttons in 6.5; footer `Neovim vX.Y.Z · N plugins`.

### 7.22 Statusline and winbar — `lualine/lualine.lua`

- Theme `auto` with dark backgrounds (`#11111b` active, `#181926` inactive section c); pill-shaped
  components (rounded separators).
- Global statusline: default lualine sections, except section c = Trouble document-symbol breadcrumb
  (current function/class path) and section x = Noice message pill.
- Winbar per window: left = file path relative to cwd (pill) + git branch (pill); right = filetype.
  Inactive windows use muted colours. No winbar for oil, neo-tree, NvimTree, startify, dashboard,
  kulala_ui/kulala, toggleterm, avante/Avante/AvanteInput/AvanteSelectedFiles, codecompanion, dbui,
  dbout. Kulala's UI buffer keeps its own winbar (wrapper in `M.config`).

### 7.23 Messages and UI helpers

- **Noice**: classic bottom search, command palette (cmdline + popup menu together), long messages to a
  split, mode messages as notifications, LSP hover/markdown rendering overridden; `vim.ui.select` left to
  telescope-ui-select. Commented view tweaks kept.
- **which-key**: defaults plus names for the `<leader>` groups in `opts.spec` (b Buffers, c Code/commits,
  d Diagnostics/database, f Find/format/replace, g Git, i AI, ia Avante, ic CodeCompanion, j Harpoon,
  l Lines/lint/LSP/LazyGit, m Marks, n Neogit, p Terminals, R HTTP (Kulala), s Splits, t Toggles,
  w Which-key, z Trouble lists). Labels only; the keys stay in each plugin's file.
- **indent-blankline**: defaults; off for big files.
- **vim-illuminate**: highlights other occurrences of the word under the cursor; paused for big files.
- **todo-comments**: `TODO` also matches lowercase `todo`; highlights anywhere, not only in comments.
- **mini.icons**: icon provider for everything (mocks nvim-web-devicons).

### 7.24 Big files and startup cleanup

See 4.4. Tested cases: a 2.4 MB file and a minified file are protected, also after `:e` / `:e!`
(the detector skips only while the handler looks up the real filetype); normal files unchanged.
After `nvim .` the leftover `[No Name]` is removed once a real file opens; empty buffers created later
are kept.

### 7.26 Tool installer — `lua/alexander/tools/`

Replaces Mason as the installer of the editor tools (language servers, formatters, linters); outside programs
(git, rg, fd, node, lazygit …) are only checked.

- **Files** (one job each): `init.lua` (entry point: search path, commands, public functions forwarded to the
  others; startup loads only it and `util.lua`), `list.lua` (recipes, grouped by language A–Z, tools A–Z inside),
  `sources/` (one file per source — `npm.lua`, `pypi.lua`, `github.lua` — with the same interface `needs`,
  `available`, `latest`, `install`, optional `uninstall`; `sources/init.lua` documents it and picks a recipe's
  source; a new source = one new file), `operations.lua` (install/update/uninstall, queue of 4), `status.lua` (ours /
  Mason / system, `verify`), `platform.lua` (OS/arch, download keys, finding programs, helper-program hints),
  `launchers.lua` (`tools/bin` scripts), `window.lua` (`:Tools`), `health.lua`, `util.lua` (folders, log, running
  programs, swapping a finished copy in; JSON through `lua/alexander/util/json.lua`).
- **Where:** `stdpath("data")/tools` (`NVIM_TOOLS_DIR` overrides it, for tests): `packages/<tool>/` + `receipt.json`
  (source, version), launchers in `bin/` (unix: `#!/bin/sh exec`; Windows: `.cmd`; a recipe's `env` sets variables for that tool, e.g. pwsh on Linux). Never global, never sudo, never
  automatic. npm and GitHub installs are built next to the current copy (`<tool>.new`) and swapped in only when
  complete; a failed install or update keeps the working copy. On Windows a running program (e.g. an open language
  server) can't be replaced: the update reports it ("is it running?") and keeps the old copy. uv replaces a Python
  tool only after a successful install.
- **Search path** (`setup()` in `lua/alexander/init.lua`, before plugins): ours (`tools/bin`) → Mason (`mason/bin`)
  → system. Mason/system copies are used as they are and never changed.
- **Sources** (`list.lua`, one recipe per tool): JavaScript tools via `npm install --prefix packages/<tool>`;
  Python tools via `uv tool install` (`UV_TOOL_DIR`/`UV_TOOL_BIN_DIR` inside the tools folder); native programs
  from the official GitHub release (newest tag read from the `github.com/<repo>/releases/latest` redirect — not the
  API, which allows 60 requests/hour per address), the file for this system (`darwin/linux/win` × `arm64/x64`,
  Linux `_gnu`/`_musl`; ARM falls back to x64 on Windows and on macOS with Rosetta 2), unpacked with tar/unzip/gzip
  (Windows: the built-in `System32\tar.exe`, since Git's GNU tar reads `C:` as a host). cargo only if a tool ever
  has no ready-made build (none now). circom-lsp: Intel builds only (Rosetta on Apple Silicon; none on Linux ARM —
  there it's "not available on this system": skipped by the install commands, `–` in `:Tools`, info in the health check).
  `verify = true` (rust-analyzer): a system copy only counts if `--version` works — rustup's stand-in in
  `~/.cargo/bin` fails unless the component is added; it's ignored (health warns) and ours gets installed.
- **Tools:** lua-language-server, stylua, rust-analyzer, pyright, black, flake8, typescript (TypeScript 7: `tsc`,
  its own language server), eslint-lsp (vscode-langservers-extracted), prettier, deno, solidity-language-server,
  solhint, dockerfile-language-server, hadolint, tombi, typos-lsp, codespell, circom-lsp, kulala-fmt, markitdown
  (CodeCompanion `/fetch`), pwsh (PowerShell 7), powershell-editor-services (a **module**: `bins = {}`, one download for
  every system via the `any` asset key; it counts as installed when its files are there — no start script, no Mason or
  system copies looked up). PyPI tools: the newest release is installed exactly (`pkg==version`) with
  `--python <requires_python>`, so uv picks or downloads a Python the release supports.
- **Commands:** `:Tools` (window, tools sorted by name: ✓/✗/–, ours/Mason/system with versions and unused duplicates; `i` install ours,
  `u` update, `x` remove ours, `I` install all ours, `M` install missing, `U` update all, `l` log, `r`, `q`),
  `:ToolsInstall` (no name: our copy of every tool that isn't ours yet, even where Mason or the system has one; with
  names: our copy of those), `:ToolsInstallMissing` (only tools found nowhere: not ours, Mason's or the system's),
  `:ToolsUpdate` (our copies: newest npm/PyPI/GitHub version; others only reported), `:ToolsUninstall`, `:ToolsLog`
  (`tools/tools.log`). At most 4 installs at a time; results as one notification. (Until 2026-12-14: `:ToolsInstall`
  without names installed only missing tools and `:ToolsInstallAll` installed ours of all.)
- **Mason** is the second choice: quick installs of tools that have no recipe yet work at once (Mason's folder is
  second on the search path); a tool worth keeping gets a recipe in `list.lua`.
- **Health:** `:checkhealth alexander.tools` — system (+ Rosetta), search-path order, installers (curl, tar, npm, uv;
  unzip/gzip on Linux) with the install command for this system, each tool's copies (a warning when a listed tool
  isn't our own copy: Neovim uses Mason's or the system's meanwhile; fix: `:ToolsInstall <name>`), outside programs.
- **Tests:** `.github/workflows/tools-test.yml` (manual, or on changes to the installer/test) on fresh Windows x64
  and Windows ARM machines (GitHub; macOS and Linux are tested locally, see below): install all, start each tool by name, start `lua_ls` and `tsc`
  (`.github/tools-test/`). Also tested locally: macOS, Docker Ubuntu 24.04 ARM and x64.
- **Whole-config test:** `.github/workflows/config-test.yml` (pushes to the test branch `tools-installer-test`,
  Windows x64 + ARM) and the same `.github/config-test/run.lua` locally: macOS in a clean Tart VM
  (`ghcr.io/cirruslabs/macos-tahoe-base`, macOS 26, `tart run --no-graphics --dir=…:ro`, `tart exec`), Linux in Docker
  (Ubuntu 24.04 arm64; amd64 is emulated and too slow for Avante's cargo build within lazy's 15 min). Fresh machine, `XDG_CONFIG_HOME` = checkout, `Lazy! restore` (lockfile versions, builds), `:ToolsInstall`, `Lazy
load all`, build results (Avante libraries, parsers required; fzf-native, LuaSnip jsregexp optional), Lua/TS/Python/
  Rust/JSON/Markdown files (LSP attach, Treesitter, conform formatting), health checks (`.github/config-test/run.lua`).
  Only on CI machines (`CI=true`) it installs the tools; on your own machines it changes nothing and only checks.
  `NVIM_TS_PARSERS=lua,vim,…` (only set there) limits nvim-treesitter's parser list; normally `"all"`.

---

## 7.25 tmux companion setup (outside the repo)

The config is used inside tmux 3.8. tmux's own files are outside this repo (`~/.tmux.conf`,
`~/.tmux/scripts/tmux-project.sh`; all settings in `TMUX_PLAN.md` § Final state). What matters for Neovim:

- Prefix is **Ctrl+\\**, so Neovim's built-in `Ctrl+\\ Ctrl+n` (terminal escape) needs the prefix pressed twice;
  this config uses `Ctrl+x` for that anyway.
- tmux takes these keys without a prefix, everywhere: Alt+Shift+h/l (windows), Alt+Shift+j/k (sessions). In Neovim
  panes, `Ctrl+h/j/k/l` and `Ctrl+Shift+h/j/k/l` are passed to Neovim (smart-splits decides).
- image.nvim inside tmux: see 7.19 (pictures are dropped on redraw).

## 8. Outside the repository

| What                                         | Where                                                                                                                |
| -------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| Neovim binaries (bob)                        | `~/.local/share/bob` (`v0.13.0`, `v0.12.7`); bob config `~/Library/Application Support/bob/config.json` points there |
| Plugins                                      | `~/.local/share/nvim/lazy/` (lazy-rocks for rocks)                                                                   |
| Mason tools                                  | `~/.local/share/nvim/mason/`                                                                                         |
| Treesitter parsers                           | `~/.local/share/nvim/site/parser/`                                                                                   |
| Sessions                                     | `~/.local/share/nvim/sessions/`                                                                                      |
| Database connections / saved queries         | `~/.local/share/nvim/db_ui/` (credentials; mode 0600)                                                                |
| Avante history                               | `~/.local/share/nvim/avante/`                                                                                        |
| Harpoon data                                 | `~/.local/share/nvim/harpoon/`                                                                                       |
| Kulala backend                               | `~/.local/share/nvim/kulala.nvim/bin/` (kulala-core 3.2.1)                                                           |
| Kulala license token                         | `~/Library/Application Support/kulala-core/license-token` (secret)                                                   |
| Copilot login (secret)                       | `~/.config/github-copilot/` (created by `:Copilot auth`); plugin data in `~/.local/share/nvim/copilot.lua/`          |
| Frecency database                            | `~/.local/state/nvim/file_frecency_v2.bin`                                                                           |
| Logs                                         | `~/.local/state/nvim/` (lsp.log, mason.log, conform.log, noice.log, …)                                               |
| Treesitter install stamp                     | `~/.local/state/nvim/treesitter-install-all.done`                                                                    |
| tmux config (separate app, not in this repo) | `~/.tmux.conf`, `~/.tmux/scripts/tmux-project.sh`; plugins in `~/.tmux/plugins` (TPM)                                |
| Barbar fork checkout                         | `~/projects/lua/barbar.nvim` (branch `configurable-filename-depth`, merge 3aa77e1, pushed)                           |

---

## 9. External requirements

Neovim ≥ 0.12; git, curl, C compiler, make; **tree-sitter-cli ≥ 0.26.1** (`brew install
tree-sitter-cli`); Rust/Cargo (Avante build, LuaSnip jsregexp); `rg`, `fd`; ImageMagick (`magick`);
a Nerd Font; `lazygit`; database clients for dadbod; `codex` and `codex-acp` on PATH (ChatGPT login); `claude` and
`claude-agent-acp` (`npm i -g @agentclientprotocol/claude-agent-acp`, Claude login `claude auth login --claudeai`);
for the tool installer (7.26): npm (Node), uv, curl, tar (+ unzip, gzip on Linux); a GitHub
Copilot login (completions, CodeCompanion inline fallback); Node (Copilot, JS tools); Kulala Core license.

---

## 10. Working on this config

The owner's rules are in `AGENTS.md` (structure, the owner's plugin style, where AI-written code goes, how plugins
should load, formatting, tests, docs, machines); today's state and open items in `STATUS.md`. In short: never remove a
plugin unless asked (disable with `cond = false`); keep the folder structure and the owner's comments/commented-out
code; follow the version rule (section 5); Visual mappings use `x`; update `CHANGELOG.md`, `MIGRATION_NOTES.md`,
`STATUS.md` **and this guide** with every change (at the latest before each commit), including the snapshot line at the
top; test changes; ask before outward actions (push, installs, downloads).

Tests (all in `.github/`, details in `AGENTS.md` § Tests):

| Test                | Run                                                                          | What it checks                                                                                                                                                                                                            |
| ------------------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Unit tests          | `nvim --headless -u NONE -i NONE -n -l .github/unit-test/run.lua --coverage` | the config's own code (tool installer, local AI, neo-tree layout, file references, big-file protection, plugin helpers) with fakes, offline, in seconds; sealed in a temporary home folder; line coverage per file (100%) |
| Break test          | `… -l .github/unit-test/mutate.lua <file> <spec-filter>` or `… --all [jobs]` | makes small mistakes in a file one at a time and lists those no test catches; `--all` runs every file, in parallel, supervised                                                                                            |
| Startup test        | `… -l .github/startup-test/run.lua`                                          | which plugins load for `nvim`, `nvim <file>`, `nvim .`; file plugins work on a file opened at start, later, or restored; startup times                                                                                    |
| Behaviour snapshot  | `.github/snapshot/snapshot.lua` (see its header)                             | every key, command, option, autocommand and plugin setting, to compare before/after a change                                                                                                                              |
| Whole config        | `nvim --headless -c "luafile .github/config-test/run.lua"`                   | every plugin loads, language servers, Treesitter, formatting, health checks                                                                                                                                               |
| Tool installer (CI) | `.github/workflows/tools-test.yml`                                           | real installs of every tool on fresh Windows machines                                                                                                                                                                     |

Every test program uses `.github/watchdog.lua`: it stops itself and every process it started when its caller is gone or
its time limit passes (also in endless loops), so no test can keep the computer busy after it should have ended.

Adding a plugin: create `lua/alexander/plugins/<name>/init.lua` (spec) and `<name>.lua` (opts/keys);
lazy picks it up automatically. Keys go in the module's `M.keys` (lazy key specs), so they appear in
which-key and load the plugin on first use.

---

## 11. Known quirks and open items

- `<C-]>` can time out on the first lookup of a session (1 s `tagfunc` limit); retry or use `gd`.
- `Ctrl+Shift` keys (`<C-S-h/j/k/l>`, `<C-S-P/N>`) depend on the terminal reporting them; inside tmux
  they need extended keys (see `TMUX_PLAN.md`).
- fzf-lua, mcphub, nvim-dap: installed but switched off (`cond = false`) until configured (`TODO` comments).
- Dimming trial and colorful-winsep (7.13) are temporary.
- Open ideas and what is waiting for the owner: `STATUS.md`.
