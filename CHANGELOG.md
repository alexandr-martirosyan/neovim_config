# Configuration changelog

## 2026-10-11 — configuration repair and plugin upgrades

### 1. Preserve the starting configuration

- Work is isolated on `codex/nvim-plugin-upgrade`.
- The original configuration, uncommitted edits, lockfile, and installed plugins were backed up before editing.
- Existing plugin folders and separate spec/configuration files are retained. Unused plugins will be disabled, with their declarations and configurations kept.

See [MIGRATION_NOTES.md](MIGRATION_NOTES.md) for implementation decisions, compatibility details, exact plugin revisions, checks, and rollback instructions.

### 2. Make startup and shortcuts predictable

- Editor options, leaders, provider settings, diagnostics, and core mappings initialize before plugins. Lazy's update checker and fallback colorscheme now use the correct options.
- Plugin shortcuts moved into the plugins' existing configuration modules, so first use loads the correct plugin and disabled plugins no longer expose broken shortcuts.
- Relative line numbers now toggle with `<leader>lr`; `<leader>rn` remains LSP rename. `<leader>pt` selects a ToggleTerm terminal. Copilot Chat reset loads its plugin correctly.
- Duplicate editor autocmds/filetype registrations were consolidated; custom highlights survive colorscheme changes.

### 3. Clarify language tooling

- An explicit LSP allowlist controls activation, including servers installed during a session. Opening a new file now loads LSP and lint support.
- Lua library discovery uses lazydev; Deno uses upstream root detection with a guard against overlapping a nested Node project. Circom's root callback is repaired but remains opt-in.
- Mason installation commands inspect the current installed packages; reinstall now actually forces installation.
- Diagnostic display has one configuration owner. Manual formatting is preserved, with Prettier added for JSX/TSX. Linting skips special buffers and avoids redundant window-entry runs.

### 4. Keep completion and optional plugins coherent

- Completion and autopairs load on entering Insert mode without a dependency cycle. Copilot completion loads with completion rather than forcing it at startup.
- Tab still confirms completion; outside the completion menu it expands/jumps through snippets. Shift-Tab jumps backward. Leaving Insert mode no longer cancels the active snippet.
- Unused cmp sources, extra Neogit pickers, legacy popup/debugger dependencies, Copilot NES, and LuaFileSystem remain declared but disabled.
- Scope now initializes tab-local buffer tracking. LazyGit loads on demand. Floating terminals adapt to current dimensions and support headless operation.
- The local Barbar checkout is preserved, with a remote fork fallback for machines without it. The lockfile is now eligible for Git tracking.

### 5. Migrate current plugin APIs

- Updated 38 of the 72 installed plugin repositories; the remaining 34 already matched their selected stable release/branch. Retained disabled plugins were updated too.
- Treesitter now uses `main` and Neovim's highlighting API, installing every available parser (as before) with dedicated HTTP parser ownership. Installed the required Tree-sitter CLI.
- Telescope moves from 0.1.8 to 0.2.2, retaining the flex layout and fzf/frecency/media/UI-select/Trouble integrations.
- Colorful Winsep moves from the deleted alpha branch to main, retaining bold separators with animation and extra two-window indicators disabled.
- CodeCompanion and Avante use the installed Codex agent's correct `chat-gpt` authentication ID. Avante's ACP-mode shortcut uses its current command; history and explicit tool permissions are preserved. Avante's new Cargo libraries were built.
- AI frontends and Harpoon load through their own commands/keys. Lualine no longer forces Noice/Trouble to initialize; symbols appear when LSP attaches, and the Kulala winbar workaround is retained.
- Copilot moves to v3's native backend; existing credentials are preserved. Kulala moves to 6.33.1 at your request, and its backend is now activated with your license token (see section 8).

### 6. Verify and document the final behavior

- Added Avante's newly required command-parser/logging dependencies; repaired the nested Node-in-Deno overlap found during acceptance.
- Built Kulala's current HTTP grammar, corrected the demo's parsed-response assertions, and verified the demo with mocked responses.
- Startup/lazy loading, real existing/new-file Lua LSP attachment, root selection, AI links, snippets, search, folds, terminals, icons, file explorers, and retained Git/database setup passed focused checks.
- Added consistent formatting settings and documented prerequisites, recovery, all selected plugin revisions, token setup, and intentionally deferred alternatives.
- Real AI authentication and terminal image rendering remain manual acceptance checks.

### 7. Follow-up review corrections

- Treesitter installs every available parser again, restoring the old "all" behavior; the 24-language list had dropped languages such as SQL (Dbee) and diff/gitcommit (Neogit). On the next interactive start, Neovim builds the missing parsers once in the background (no command needed).

### 8. Post-review fixes

- `<leader>fm` (manual format) and `<leader>ll` (lint now) work again. They had been moved into the Conform/nvim-lint modules but were never attached to those plugins, so Conform never loaded and formatting did nothing. `:ConformInfo` also loads Conform now.
- The `nvim` on your PATH (managed by bob) now runs Neovim 0.12.6, the latest stable. It was still 0.11.7, which the upgraded Avante and Treesitter do not support; the earlier testing used Homebrew's separate 0.12.6. 0.11.7 stays installed for rollback (`bob use 0.11.7`).
- Every available Treesitter parser is now installed, not only the 24 that were built before.
- Kulala is activated: the license token is saved globally (one time, used by every `.http` file) and backend 1.3.1 is installed. Sending a request shows the response normally.
- `<leader>fm` formats `.http` files again with kulala-fmt. The earlier migration assumed Kulala's language server formats HTTP files, but it does not, so formatting `.http` files silently did nothing. kulala-fmt is back in the `:MasonInstallAll` list.
- On machines without your local Barbar checkout, the config now installs your fork's `filename_depth` branch. It was pinned to the fork's master, which is plain upstream and lacks your tab-label fix.
- Tab (buffer) icons come from mini.icons again, as before the migration; the migration had switched them to nvim-web-devicons. Any plugin that asks for nvim-web-devicons gets mini's stand-in.
- Comment.nvim is enabled again. Disabling it had removed `gbc`/`gb` (block comments) and `gco`/`gcO`/`gcA`; ts-comments stays enabled alongside it, as before.
- Your comments and commented-out code that the migration deleted are restored: the section headers and spare mappings in `mappings.lua`, the Barbar command notes (now next to Barbar's shortcuts), the Bufferline test mappings (now in the Bufferline config), the old nvim-cmp config block, the LSP handlers snippet, and the lualine highlight notes.
- Your local Barbar fork is up to date with upstream (3 fixes merged, including Neovim 0.13 compatibility). The merge is local only and not pushed.
- Barbar's slanted tab edges look right again. The Catppuccin update started applying its own colours to every plugin it detects, which painted Barbar's tab edges solid blue and changed other plugins' colours you never chose (for example a red Colorful Winsep separator). Catppuccin now uses the same set of plugin colours it had before the update.

### 9. Completion: nvim-cmp → blink.cmp

- Completion now runs on blink.cmp 1.10.2 with its fast (Rust) matcher. nvim-cmp, its sources (LSP, buffer, path, LuaSnip) and copilot-cmp are disabled, not removed; their configuration is untouched, so switching back is a matter of flipping `cond`.
- Same shortcuts: `<Tab>` accepts the selected/first item or expands/jumps a snippet, `<S-Tab>` jumps back (both also work while a snippet placeholder is selected), `<C-n>`/`<C-p>` select, `<C-Space>` opens, `<C-e>` closes, `<C-f>`/`<C-d>` scroll the docs. No new blink default keys were added.
- Same sources and look: Copilot (now via blink-copilot), LSP, LuaSnip snippets (friendly-snippets included), buffer words shown together with LSP items, paths, and lazydev in Lua files. Same rounded menu with lspkind icons on the left and the source icons on the right, same docs window, ghost text on, no command-line completion.
- Avante's `@` mentions, `/` commands and `#` shortcuts keep working through blink.compat. CodeCompanion switches to its blink integration automatically.
- Brackets after accepting a function now come from blink itself instead of nvim-autopairs' cmp hook; autopairs still pairs brackets while you type.
- Language servers get their completion capabilities from blink.

### 10. Copilot and plugin cleanup

- Copilot next edit suggestions (NES) are on, via copilot-lsp. After you change text, Copilot may preview the edit you are likely to make next, anywhere in the file. In Normal mode, `<Tab>` jumps to it and applies it, `<Esc>` dismisses it; with no suggestion both keys do what they did before (`<Esc>` still clears search highlighting). Inline completions still come through the blink menu.
- CopilotChat is removed (config, `<leader>ip…` shortcuts, installed files).
- popup.nvim is removed: nothing uses it any more.
- Bufferline is removed (config folder, including its spare test mappings); it was never installed.
- fzf-lua, mcphub and nvim-dap are enabled but not configured yet. Each has a `TODO:` note next to it, so they show up in `<leader>ft` (TODO search). Nothing else changes: pickers still use Telescope.
- luafilesystem is removed (config folder, installed copy, its compiled rock, lockfile entry). Nothing used it; Neovim's built-in `vim.fs`/`vim.uv` cover the same needs.
- mini.pick is removed (it was only one of Neogit's optional pickers; you use Telescope).
- Copilot next edit suggestions are off again and copilot-lsp is removed (no code changes since Dec 2025, feature still experimental). Normal-mode `<Tab>` and `<Esc>` are back to their usual behavior only. Copilot completions in the blink menu are unchanged. If you want next edit suggestions later, sidekick.nvim (with Copilot as a native language server) is the suggested route.

### 11. Plugin version rule

- New rule, written in `configs/lazy.lua`: every plugin follows its main branch (newest code) unless it actively publishes releases; those use `version = "*"`, the newest stable release, **including new major versions** (no more `^6.33.1`-style ceilings).
- "Actively publishes releases" means the newest release is under a year old and close to the main branch. On releases: LuaSnip, blink.cmp, catppuccin, CodeCompanion, copilot.lua, image.nvim, indent-blankline, Kulala, lazydev, mason, mason-lspconfig, mini.icons, neo-tree, nvim-lspconfig, oil, render-markdown, Telescope, todo-comments.
- Plugins whose releases are old and far behind (fzf-lua, Neogit, nvim-web-devicons, conform, Dbee, nvim-dap, gitsigns, Comment.nvim, plenary, focus, toggleterm, telescope-frecency, Noice, which-key, Trouble, and others) follow main, so none of them was downgraded to an old release.
- Exceptions: Treesitter stays on `branch = "main"` (its only release is the old pre-rewrite version), Avante stays on main (its README says never to use `"*"`), Harpoon and Colorful Winsep keep their branches (no releases).
- What changed on disk: 11 plugins moved to match the rule. catppuccin went to its v2.0.0 release and neo-tree to 3.42.0 (both slightly older than the main-branch code they were on); toggleterm, telescope-frecency and blink.compat moved forward to their main branch. telescope-frecency converted its ranking database to a new format on first use (rankings may shift slightly; the old file is kept).
- Because new major versions now install automatically, `:Lazy update` can bring breaking changes. Read the update summary, and if something breaks, roll that plugin back from `:Lazy` (or with the lockfile).

### 12. Shortcut cleanup

- Visual `J`/`K` are back to Neovim's built-ins (join selected lines / look up the selected word). Moving a selection still works with `<A-j>`/`<A-k>`.
- The Insert-mode `<C-h>`/`<C-j>`/`<C-k>`/`<C-l>` cursor keys are disabled (kept commented in `mappings.lua`), which restores the built-ins: `<C-h>` deletes the previous character, `<C-j>` starts a new line, `<C-k>` types special characters (e.g. `<C-k> e :` gives `ë`).
- Visual `p` is back to the built-in (paste, and the replaced text becomes the register). Use Visual `P` to paste without overwriting the register; the old `"_dP` mapping is kept commented in `mappings.lua`. This also stops `p` from pasting when typed inside a snippet placeholder.
- Avante: `<leader>ian` is now consistently **new ask** (a fresh question about the current file/selection; works in Normal and Visual mode) and **new chat** moved to `<leader>iaN`. Before, two settings fought over `<leader>ian` and new chat had no working key. `<leader>ian` also loads Avante now, so it works as the first Avante key you press.
- LSP shortcuts now use Neovim's built-ins: `grr` references, `grn` rename, `gra` code action, `gri` implementation, `grt` type definition (your `gr`, `gi`, `<leader>rn`, `<leader>ca`, `<leader>D` are commented out). `gr…` keys no longer wait 400 ms, and built-in `gi` (continue typing where you last stopped) works again. `gd`, `gD`, `gh`, `<leader>sh` and the workspace keys are unchanged.
- Avante zen mode moved from `<leader>az` to `<leader>iaz`, so `<leader>a` (Harpoon add) runs instantly instead of waiting 400 ms.
- Visual-mode shortcuts no longer fire while you type into a snippet placeholder (Select mode). Your window keys, `<`/`>`, `<A-j>/<A-k>`, and the Visual keys of Avante, CodeCompanion, Gitsigns and Kulala are now Visual-only. They work exactly as before in Visual mode; typing `<`, `>`, Space and so on into a placeholder now just types.
- Avante's own automatic shortcuts are off (they always included Select mode). Every Avante key is defined in your Avante config instead, including the four it used to add by itself: `<leader>iad` debug, `<leader>iaC` toggle selection, `<leader>iaS` toggle suggestion, `<leader>iaB` add all open buffers.
- Code lens is on: in files whose language server supports it (e.g. Rust), small labels like `▶ Run Test | ⚙ Debug` appear above code. `grx` runs the one on the current line, `<leader>lc` toggles them for the current file.
- Barbar "pin buffer" moved from `<A-p>` to `<leader>bp`. `<A-n>`/`<A-p>` are now vim-illuminate's next/previous occurrence of the word under the cursor (defined explicitly, so plugin load order no longer matters).
- Harpoon moved to its own `<leader>j` group: `<leader>ja` add file, `<leader>jj` menu (was `<leader>a` and `<leader>hi`). `<leader>fp` (Telescope list) and Ctrl+Shift+P/N (previous/next) are unchanged. `<leader>a` is now free.

### 13. Plugin review follow-ups

- `<leader>fr`: recent files ranked by how often and how recently you open them (telescope-frecency, previously loaded but unused). `<leader>fo` (plain recent files) is unchanged.
- Git hunk keys moved from `<leader>h…` to `<leader>g…`, next to `<leader>gt` (git status): `gs` stage hunk, `gr` reset hunk (both also in Visual mode), `gS` stage buffer, `gu` undo stage, `gR` reset buffer, `gp` preview, `gb` blame line, `gd` diff, `gD` diff against last commit. `]c`/`[c`, `ih`, `<leader>tb`, `<leader>td` are unchanged.
- image.nvim now picks its image method from the terminal: Sixel in iTerm2 and Windows Terminal (including WSL), kitty's method in kitty, Ghostty and WezTerm, and stays off (installed, not loaded) in other terminals. It uses the ImageMagick command instead of a compiled Lua library. Not yet confirmed visually in iTerm2.
- New: nvim-surround. `ysiw"` surrounds a word with quotes, `cs"'` changes `"` to `'`, `ds"` deletes them, `S"` in Visual mode surrounds the selection.
- Toggling neo-tree no longer breaks your window layout. Opening the tree shrinks every window by the same factor (a 50/50 or 70/30 split keeps its ratio); closing it puts back the exact widths you had. If you resize windows while the tree is open, closing scales your new proportions up instead. Fixed-width panels keep their width, heights are never touched, and closing the tree with `:q` is handled too.
- New split keys: `<leader>sD` opens a full-width window at the bottom (spanning all columns, `:botright split`), `<leader>sS` a full-height window on the far right (`:botright vsplit`). `<leader>sd`/`<leader>ss` still split only the current window.
- Window separators are now thick lines (`┃` `━` with matching corners) in a visible grey (`#6e738d`) between **all** windows, so two unfocused windows side by side no longer blend together. Colorful Winsep still colours the focused window's borders. The old colour `#313244` was almost the same as the background.
- The line between neo-tree and your code now uses the same thick grey separator. Catppuccin's neo-tree colours had made it invisible (drawn in the background colour).
- `nvim .` no longer leaves an extra empty `[No Name]` buffer focused after you open your first file. When Neovim starts on a folder, neo-tree now loads during startup, so the file tree opens immediately (no `<C-n>` needed), and the empty placeholder buffer is removed once you open a real file. Other starts (`nvim file`, plain `nvim`) are unchanged.
- Oil (`-`) now opens as a clearly framed popup: rounded border, the current folder as its title, and 80% of the screen. Before, it had no border and filled the whole editor, so it looked like you were still inside the file (whose title bar and tab stayed visible).
- Go to definition works again inside your own config modules (e.g. `gd` on `toggleterm.keys` or on a `require("alexander....")` path). The version-rule change had moved lazydev back to its last release (v1.10.0, Oct 2025), which cannot resolve modules in your own `lua/` folder; lazydev follows its main branch again, where this is fixed.

### 14. Plugin versions follow each plugin's own docs

- Replaces the version rule from section 11, which had moved several plugins back to older releases (lazydev, neo-tree, image.nvim, nvim-lspconfig, mason-lspconfig, catppuccin, oil, render-markdown).
- New rule: each plugin uses what its own install docs recommend. Where the docs give no version, it uses your original setting, and otherwise its default branch (newest code).
- Back to your original/docs settings: neo-tree `branch = "v3.x"`, LuaSnip `"v2.*"`, window-picker `"2.*"`, toggleterm `"*"`, telescope-frecency `"*"`, CodeCompanion `"^19.0.0"`.
- Per the docs: blink.cmp `"1.*"` (its README warns v2 has breaking changes; `"*"` would have installed v2 as soon as it is released), blink.compat `"2.*"`, nvim-surround `"^4.0.0"`.
- Default branch again (no version given by the docs or by you): catppuccin, image.nvim, nvim-lspconfig, mason, mason-lspconfig, oil, render-markdown, copilot.lua, Kulala, indent-blankline, todo-comments.
- Unchanged and already matching their docs: Telescope `"*"`, mini.icons `"*"`, Avante (main), Harpoon (`harpoon2`), Treesitter (`main`), lazydev (main).
- Result: no plugin is older than before section 11. Re-checked LSP, Treesitter, completion and snippets, formatting, Kulala, the neo-tree layout, tab colours, and go-to-definition in your config.- Refinement: a README can say "use releases" while the maintainers have quietly moved to the main branch. Where the last release is old but main is still actively fixed, the plugin follows main. Applied to Telescope (last release Feb 2026, 29 fixes on main since, incl. a Neovim 0.12 deprecation fix) and telescope-frecency (last release Sep 2025, Neovim 0.12 fix on main). LuaSnip, neo-tree, CodeCompanion, nvim-surround and mini.icons release regularly and stay on releases; toggleterm, blink.compat and window-picker have no newer work on main either. blink.cmp stays on 1.x on purpose (main is the breaking v2). Re-tested all Telescope pickers.

### 15. Queued plugin changes

- **Start screen (Alpha)** rebuilt with your real tools: press `e` new file, `f` find file, `r`/`o` recent files (frequent first / latest first), `g` find text, `s` restore session, `t` file tree, `n` Neogit, `l` LazyGit, `c` Neovim config, `L` Lazy, `m` Mason, `h` check health, `q` quit. The old buttons pointed at someone else's keys.
- **Big-file protection:** files over 1.5 MB or with very long lines (minified JSON/JS) open with Treesitter, language servers, linters, folds, word highlighting and indent guides off for that file (simple syntax colours stay). A short notice says so.
- **Code structure text objects** (nvim-treesitter-textobjects): `af`/`if` function, `ac`/`ic` class, `aa`/`ia` argument, `al`/`il` loop, e.g. `vaf`, `dif`, `cia`, `yac`. `]f`/`[f` jump to the next/previous function start, `]F`/`[F` to its end.
- **Project-wide find & replace** (grug-far): `<leader>fs` (word under cursor, or the Visual selection), `<leader>fS` (current file only). In the panel: type the replacement, review the preview, `\r` replaces all, `g?` shows all keys. `/` and `:s` are unchanged.
- **Pinned context** (treesitter-context): the function/class you are in stays visible at the top while scrolling, at most 3 lines (innermost kept). `<leader>tc` changes the limit while you work (`0` = no limit).
- **Sessions** (auto-session): open files and window layout are saved per folder on quit and restored on start (`nvim .` or plain `nvim` in that folder). File tree, terminals and AI panels are not saved, so they never come back broken. Home, Downloads and `/` are excluded. `:AutoSession restore / delete / search` for manual control.
- **Database UI: Dbee → vim-dadbod-ui.** `<leader>db` opens the database drawer. Your two connections and your saved query were moved over (Dbee's own files are untouched). SQL completion (tables, columns) now shows in the blink menu in `.sql` files. Dbee is disabled, not removed.
- telescope-media-files removed (config, installed copy, lockfile entry).
- fzf-lua stays enabled but unconfigured; Noice, indent-blankline, mcphub unchanged; winshift stays disabled; flash not added.
- A temporary `picture.png` in the config folder is there to test image display (`:e picture.png`); delete it afterwards.
- Verified by you: image.nvim shows images in iTerm2 (Sixel); the test picture was deleted. Dimming of inactive windows stays on for now; colorful-winsep stays installed but disabled.
- `AGENTS.md` (and `CLAUDE.md`, which loads it) records where things stand, your rules for changes, and what is still open, for any AI assistant working on this config.

### 16. Fixes after the handoff

- Starting Neovim in the config folder no longer shows "Error restoring session, disabling auto save" and no longer reopens the deleted `picture.png`. The saved session had frozen the image viewer's settings; restoring them failed, and because a failed restore turns auto-save off, the broken session was never replaced. The broken session was deleted, and sessions no longer store per-window settings (file type and bars are set normally when a file opens). A session that mentions a file you deleted now just restores the rest.

### 17. Review fixes (Codex review of `main`)

- `<leader>fS` (find & replace in the current file) now really stays in that file: file names with spaces work, and in a buffer that isn't a saved file (e.g. an empty new buffer) it shows a warning instead of searching the whole project.
- Neo-tree's proportional layout also works when you add a full-width split (`<leader>sD`) while the tree is open: closing the tree now gives its space back only to the windows next to it, so their proportions are kept (before: 120/79 became 95/104).
- The empty-buffer cleanup after `nvim .` now runs only once, for the startup placeholder. Empty buffers you create yourself later are no longer deleted.
- README updated (vim-dadbod-ui instead of Dbee, Bufferline removed, all Treesitter parsers, `.http` formatting via kulala-fmt, Comment.nvim keys); the migration notes are marked as a historical record.

### 18. Config guide and lost icons

- New `CONFIG_GUIDE.md`: a full description of the config — folder structure, startup order, every option, every plugin (enabled, disabled, removed) and what it does here, every shortcut with its mode and the file that defines it (including LSP, Kulala, database and plugin-panel keys and the Neovim built-ins you rely on), how each feature works, and where data lives outside the repo. Its top says which commit it matches and how to check whether it is still current. `AGENTS.md` now requires updating it with every change.
- Completion menu: the Copilot and LSP source icons (and the Copilot kind icon) are back; they had become empty during the blink migration.
- Start screen: 9 of the 14 buttons had lost their icons (new file, recent, session, Neogit, LazyGit, config, Mason, health, quit); they have icons again.

### 19. Colours for languages Treesitter no longer supports

- `~/.tmux.conf` (and other files whose Treesitter support was dropped: Prolog, muttrc, robots.txt, Neorg, zathurarc, …) is coloured again, using Neovim's classic syntax colours. An old leftover Treesitter parser without colour rules used to switch the classic colours off and colour nothing. Languages with full Treesitter support (Lua, HTTP, JSON/JSONC, …) are unchanged.

### 20. No plugin-update popup on every start

- Lazy still checks for plugin updates in the background, but no longer shows a notification on every start. Most plugins follow their newest code, so there was almost always something new. Open `:Lazy` to see and install updates (`U` updates all).

### 21. One set of window keys for Neovim and tmux (smart-splits)

- New plugin smart-splits.nvim (with its tmux backend). `Ctrl+h/j/k/l` still move between Neovim splits, and at the edge they continue into the neighbouring tmux pane (and back). `Ctrl+Shift+h/j/k/l` still resize by 1, but now move the border in the direction of the key, and also resize tmux panes. Outside tmux everything works as before, without warnings. Needs a matching block in `~/.tmux.conf`. The old mappings stay commented in `mappings.lua`.

### 22. Images inside tmux

- Images (image.nvim) now also work when Neovim runs inside tmux in iTerm2. Inside tmux the terminal name is "tmux", so the image setup used to switch itself off; it now also recognises iTerm2 by the `LC_TERMINAL` variable that tmux passes on. Requires `allow-passthrough on` in `~/.tmux.conf` (already set).
- Opening a picture directly (`nvim picture.png`) shows the image instead of raw bytes, in tmux and outside. image.nvim used to load only together with the file tree, after the picture had already been read; it now loads as soon as an image file is opened. (`:e picture.png` inside Neovim already worked.)
- Inside tmux, pictures are drawn by tmux itself (tmux 3.8 from Homebrew supports Sixel images), so they appear in the right pane. Before, image.nvim sent them past tmux straight to iTerm2, which drew them in the wrong place and tmux painted over them (empty buffer).
- Known limitation inside tmux (left as is, you rarely view pictures in Neovim): a picture disappears after almost any screen refresh — a popup closing (e.g. the "'modifiable' is off" notification when pressing `i`), switching buffers, or opening a picture after another file — and stays gone until Neovim is restarted. Outside tmux pictures work normally. Yazi shows pictures fine inside tmux.

### 23. tmux setup finished

- tmux is fully set up (prefix Ctrl+\, Neovim-style split/pane keys, smart-splits, Alt+Shift keys for windows and sessions, Catppuccin bar, manual session saving, which-key menu `prefix Space`, LazyGit popup `prefix g`, project switcher `prefix f`). Everything is listed in `TMUX_PLAN.md` § Final state.
- The tmux config stays outside this repo (`~/.tmux.conf`, `~/.tmux/scripts/tmux-project.sh`): tmux is a separate app. A short-lived copy in `tmux/` with links was removed again at your request.

### 24. Claude (Pro plan) in Avante and CodeCompanion

- Claude is available next to Codex, using your Claude Pro subscription through Zed's adapter `claude-agent-acp` (installed with npm). It uses the `claude` command's own login: run `claude auth login --claudeai` once in a terminal. No API key and no token in any file.
- Avante: new provider `claude-code`; switch with `<leader>iap` (Codex stays the default). Claude asks before changing files, as Codex does.
- CodeCompanion: the chat now starts with Claude (`<leader>icc`); change to Codex or Ollama inside a chat with `ga`. Inline edits and commands stay on your local Ollama model (agents only work in the chat). _(Ollama part superseded by section 25.)_ The terminal mode (`<leader>icx`) keeps Codex; `:CodeCompanionCLI agent=claude_code` uses Claude.

### 25. No local AI configured (templates only)

- Removed every local-model setting (the Ollama DeepSeek adapter in CodeCompanion and the commented Ollama/Qwen blocks in both plugins). Only Codex and Claude are configured.
- CodeCompanion's inline edits, commands and background tasks have no adapter set any more, so they use CodeCompanion's default, GitHub Copilot (Copilot Free works with a monthly limit). Claude and Codex subscriptions can't do these (they need a plain API).
- Both configs contain commented templates for local servers — oMLX (port 8000), llama.cpp (8080), LM Studio (1234) — for the OpenAI-style and the Anthropic-style API. Uncomment one and set the model when you want a local model.

### 26. Fixes from a second review (Gemini, checked by Claude)

- Big files stay protected after `:e` / `:e!`. Before, reloading a big file switched Treesitter, the language server and linters back on.
- `<leader>wk`: pressing Esc (or Enter with nothing typed) at the "WhichKey:" prompt now does nothing, instead of opening the full key list.
- `<leader>iaF` works: adds the current file to the open Avante sidebar, or removes it if it is already in the list (it was configured but never created, because Avante's automatic keys are off). Since Avante adds the current file by itself when a chat opens, pressing it on that file removes it.
- The `<leader>` popup shows group names (Git, AI, Avante, Splits, …) instead of "+N keymaps".
- Small text fixes: gitsigns key descriptions ("stake" → "stage", a doubled "Gitsigns", `<leader>gD` now says what it compares against), a duplicate entry in the lualine list, and the swapped "active"/"inactive" labels in two lualine comments.
- winshift uses `cond = false` like the other disabled plugins (still not installed).
- Docs: tmux no longer listed as "next", startup plugin list updated (smart-splits added; image.nvim stays: neo-tree loads it on start in iTerm2).

### 27. Plugin and Mason update (2026-11-12)

- All plugins (17 had updates) and Mason tools (16 had updates) updated; config adjusted where needed.
- Avante: removed an option Avante dropped (`windows.wrap`; it wraps by itself now) and moved `<leader>iat`, `<leader>iah`, `<leader>iaM` to Avante's new command names (`:Avante toggle`, `:Avante resume`, `:Avante acp models`), so no "deprecated" warnings. Codex and Claude still connect.
- lazy now allows builds up to 15 minutes: Avante compiles its parts on every update and 2 minutes were not enough (the cut-off build would have broken Codex/Claude in Avante); 15 minutes leaves room for slower machines.
- Kulala: new engine 3.1.0 and an updated `.http` colouring parser (installed automatically / rebuilt). Request scripts are JavaScript-only now (your files use none).
- Treesitter: the `cylc` language was dropped upstream and removed; updates no longer print "Parser not available" warnings for it or for Kulala's parser.
- kulala-fmt (formats `.http` files) now comes from npm at its newest version (4.7.0): the project moved to a new npm name, and Mason's package still points at the old one, whose version can't download the engine it needs and formatted nothing. It updates with your other global npm tools. The new version is stricter about the file format (e.g. a header needs a space after the colon).
- Removed Mason's `typos` tool (an Intel-only build that couldn't run on this Mac; Neovim doesn't use it). Homebrew's native `typos` (newest) stays.
- Tested for real: Codex in Avante answered a prompt; Kulala sent requests to public test APIs (200) and `<leader>fm` formatted the file. After logging in to Claude again, all four AI paths answered a tiny test prompt: Codex and Claude in Avante, and Claude and Codex in CodeCompanion.
- CodeCompanion's Claude chat (`<leader>icc`) never actually worked: it sent a wrong login token ("401 Invalid bearer token"). Fixed; it now uses your normal `claude` login like Avante does.
- Avante: new provider `openai` that uses your ChatGPT subscription through Avante's own login (`:Avante chatgpt login` once, then pick `openai` with `<leader>iap`). Codex (ACP) stays the default. Tested after your login: gpt-6-luna answered in 1 s. Note: `<leader>iap` opens a picker (`:AvanteSwitchProvider name` only pre-fills its search).
- New file `AVANTE_BUILTIN_LOGINS.md`: what Avante's own ChatGPT/Claude/Copilot logins would add (automatic suggestions while typing), the costs and risks, and how to turn them on later. Nothing changed in the config.
- Opened a fix for Mason's outdated kulala-fmt package: [mason-org/mason-registry#17992](https://github.com/mason-org/mason-registry/pull/17992).

### 28. Local AI in Avante and CodeCompanion

- Local AI servers can be used without editing the config: **oMLX / vLLM** (port 8000), **llama.cpp** (8080) and **LM Studio** (1234). Entries are named after the tool; the model is read from the running server. oMLX and LM Studio: only a model you have loaded is used, so nothing gets loaded by accident (both list every downloaded model and would load the one asked for). Note: Avante always has to send a model name; llama.cpp ignores it, but oMLX, LM Studio and vLLM need the right one, which is why it's read from the server.
- Avante: pick `omlx_vllm`, `llama_cpp`, `lm_studio` or `auto_local` (first one running) with `<leader>iap`.
- Neither plugin ever makes oMLX or LM Studio load a model: before every message they check which model is loaded right then. If you load a different model in oMLX mid-session, the next message uses it; if none is loaded, nothing is sent.
- CodeCompanion: inline edits, `:CodeCompanionCmd` and background tasks now use a running local AI first, then Copilot Free, and if neither is available the request fails with the plugin's usual error (nothing breaks, nothing shown at startup). In a chat, `ga` lists the local tools too.
- `<leader>il` / `:LocalAI`: shows which tools are running (✓/✗ and the model) and lets you pin one for this session, or go back to automatic.
- Start or stop a local server while Neovim is open — no restart needed. Stopping it in the middle of a request gives one error for that request only.

### 29. Own tool installer instead of Mason

- Language servers, formatters and linters are now installed by the config itself: `:ToolsInstall` (only what's missing), `:ToolsInstallAll` (our copy of everything), `:ToolsUpdate`, `:ToolsUninstall`, and `:Tools` shows a window with every tool, where it comes from (ours / Mason / system) and which copy Neovim uses.
- Tools come straight from their makers: JavaScript tools from npm, Python tools through uv, native programs as the official GitHub downloads — always the newest versions, nothing compiled, no admin rights. They live in Neovim's own folder, not globally.
- Order inside Neovim: ours, then Mason, then whatever is installed on the system. Mason stays for browsing and quick installs (`:Mason`); copies from Mason or the system are used as they are and never changed.
- `:checkhealth alexander.tools` lists what's missing on a new machine (tools, npm/uv, and outside programs like ripgrep, fd, lazygit, Node) with the install command for that system.
- Works on macOS, Linux and Windows (tested on fresh machines: macOS, Linux Intel/ARM, Windows Intel/ARM).
- TypeScript/JavaScript now uses TypeScript 7's own language server (`tsc`); typescript-language-server no longer works with TypeScript 7.
- Language servers installed by the new installer (or found on the system) now start too — before, only Mason-installed ones did.
- Whole config tested on fresh Windows (Intel, ARM), Linux and macOS machines: all plugins install, load and work (language servers, Treesitter colours, formatting). Fixes found there:
  - rust-analyzer: rustup places a stand-in program that only works if its component was added; the installer now checks that a found copy really runs, and installs its own otherwise (on such machines Rust's language server didn't start).
  - Telescope no longer fails to start where its fast sorter couldn't be built (no `make`, e.g. Windows on ARM); it uses its built-in sorter then.
  - lazy.nvim's Lua packages ("rocks") are turned off: nothing used them, and new machines would compile Lua 5.1 + luarocks for nothing (and `:checkhealth lazy` reported an error).

### 30. Plugin, Mason and Kulala update (2026-11-29)

- 15 plugins updated (Avante, copilot.lua, focus, fzf-lua, gitsigns, indent-blankline, Kulala, lazygit.nvim, mason-lspconfig, Neogit, nvim-lint, nvim-lspconfig, nvim-treesitter, render-markdown, telescope-frecency). Barbar is not touched: it points at your own fork checkout, and lazy would have moved it back to the older pinned commit.
- Mason: prettier 3.10.1 (formatting fixes only, no option changes), rust-analyzer 2026-11-23, tombi 1.11.3, typescript-language-server 6.1.0 (no longer used since `tsc`). Kulala's core program 3.1.1 (cookie fix) downloaded. Neovim 0.12.6 is still the newest release.
- Avante changes you may notice:
  - Local AI kept working: Avante's `openai` setting now always uses OpenAI's newer "Responses" API, and the local AI entries copied it, so requests would have gone to an address llama.cpp / LM Studio / oMLX don't reliably have. They now use the usual chat address again (tested with a fake server).
  - Avante no longer sends its own fixed defaults (answer length, "medium" reasoning) — each model's own defaults apply. The ChatGPT login answered normally in a test.
  - `:AvanteSwitchSelectorProvider` and `:AvanteSwitchInputProvider` were removed by Avante (the picker is still Telescope, set in the config).
  - History: `<leader>iah` (`:Avante resume`) now lists only the current provider's chats (Codex chats with Codex, and so on) instead of mixing all of them, and Avante reopens the last chat by itself on start. New: `:Avante acp sessions`, `/usage` in the chat, drag-and-drop of file names into the chat.
  - Codex and Claude over ACP: Avante rewrote its connection layer; both answered a test prompt.
- Other visible changes: fzf-lua pickers gained `Ctrl+/` (toggle preview); render-markdown keeps showing setext (`===`/`---`) underlines; lazygit.nvim can follow worktree switches (`g:lazygit_worktree_switch`, off).
- Lua language server warnings in the config cleared (type notes only; nothing behaves differently).
- Tool installer reorganised into smaller files, one per job (one file per source: npm, PyPI, GitHub), so it's easier to read and to extend. Works the same; the `:Tools` window now lists tools alphabetically, and the tool list in `list.lua` is sorted (groups and tools A–Z).

### 31. Everything on the newest version (2026-12-04)

- New rule: plugins are no longer held back on old versions. A version pin stays only where the plugin's own docs ask for one, and each such pin now carries a note to check for a newer major version on every update. That's how CodeCompanion had stayed on 19 while 20 was out.
  - CodeCompanion 19 → **20.5.0**; nvim-surround now follows its newest code (its docs call the pin optional); blink.compat follows its newest release.
  - Still pinned because their docs require it: blink.cmp 1.x (2.0 isn't released yet), LuaSnip 2.x, smart-splits 3.x, window-picker 2.x, and the branches of neo-tree (v3.x), Harpoon (harpoon2) and nvim-treesitter / textobjects (main).
- CodeCompanion 20, what you may notice:
  - Inline edits (`:CodeCompanion` on a selection) now go through an editing tool, so the model must support tool calls. Upstream says this no longer works on Copilot's free plan; with a local model, use one that supports tools.
  - In the inline diff: `ga` accepts a hunk, `gr` rejects it, `u` undoes (in a chat `ga` still switches the adapter).
  - `/fetch` uses MarkItDown, a small program on your computer: it's now installed by the config's own installer (`:ToolsInstall markitdown`; installed on this Mac). Web search uses DuckDuckGo (no key needed).
  - The Claude login workaround is gone: CodeCompanion fixed it itself. Tested: Claude answered in a CodeCompanion chat; local AI works (fake server).
- 18 more plugins updated: Avante (fixes; its own assistant can now search the web through Keenable by default — kept, your choice), conform (a fix for blank lines at the end of files on Neovim 0.12.6+), gitsigns (its diff panel separates staged and unstaged changes), Kulala 8.1.1 with its core 3.2.1, render-markdown 8.15.0, treesitter-context (now also SQL and Jinja), dadbod-ui (keys for jq query buffers), and smaller fixes in alpha, copilot.lua, fzf-lua, indent-blankline, Neogit, nvim-lspconfig, nvim-treesitter, nvim-web-devicons, oil.
- Tools: prettier 3.10.2, rust-analyzer 2026-11-30, tombi 1.11.4, markitdown 0.1.10 (new); Mason's rust-analyzer too. Fix in the installer: Python tools now always get their newest release — before, uv could quietly pick an old release when the newest didn't support your default Python yet (markitdown got 0.0.2 instead of 0.1.10).
- Neovim 0.12.7 (you had already switched; security and LSP fixes). Everything else the config uses was already current (Codex CLI, Claude Code, tree-sitter, the ACP adapters, kulala-fmt/kulala-ls).

### 32. Windows on ARM (Surface) and local AI on another computer (2026-12-04)

- Neovim is set up on the Surface Pro (Snapdragon X2 Elite) both on Windows and in WSL Ubuntu; two Windows fixes:
  - Avante on Windows now compiles its native parts from source when Rust is installed, as on the Mac. Before, Windows downloaded the parts of Avante's last release, a month older than the code the config follows, which could make Avante fail in odd ways. Without Rust it still downloads them.
  - Kulala has no Windows ARM version of its core program; on Windows ARM it now uses the Intel version, which Windows runs through its built-in emulation.
- Local AI can run on another computer, without any per-device setting: hosts are listed in `local-ai.json` in the config folder (kept out of the public repo, but it travels with the config to your machines). Add them from Neovim — `:LocalAI host add mac aleksandrs-macbook-pro`, or a link: `:LocalAI host add tunnel https://… lm_studio` — and Neovim finds them automatically (this computer first, then each host), or pick one with `:LocalAI host` (each machine remembers its pick). `:LocalAI status` shows what's reachable, `:LocalAI key` enters a key for the session. Without the file, only this computer is used — a fresh copy of the config needs no settings. The Mac's servers have to listen on the network for this (and should check a key) — see CONFIG_GUIDE 7.16.
- The health check no longer warns about rustup's rust-analyzer stand-in when the config's own copy is used (just a note). The whole-config test now also notices when Avante's native parts are incomplete (it had passed with old downloaded parts on Windows).- Copy and paste in Neovim inside WSL now go straight to the Windows clipboard (win32yank, like Neovim on Windows); the Mac keeps its own clipboard. Picture display (image.nvim) is off in Neovim on native Windows, which it doesn't support — it showed a warning at every start; WSL in Windows Terminal still shows pictures. Kulala on Windows gets Git's certificate list, because its core couldn't verify HTTPS sites there.
- Result on the Surface: everything works on Windows and in WSL — Avante (built from source on Windows ARM), Kulala (HTTPS requests on Windows too), language servers, Treesitter, formatting, tools, the clipboard both ways; the whole-config test passes on both.
- graphify (the code map tried for this folder) is removed: it couldn't read the Lua config well and refreshing it cost a lot.
- Avante's model list (`<leader>iam`, `:AvanteModels`, `/models`) is always fresh now: a model you load or unload while Neovim is open shows up right away (before, Avante kept the first list until you restarted Neovim). For local AI it shows only the models loaded right now; for oMLX it used to list every model on disk. Switching models works as before; requests and prompt caching are unchanged. **Note: this changes Avante's default behaviour** (Avante normally keeps the list until restart). To go back: comment out `M.fresh_model_lists()` in `ai/avante/avante.lua` (fresh lists) and/or the `list_models` line in `ai/local_ai.lua` (loaded-only list).

### 33. Update 2026-12-06

- Plugins: Avante (keeps the chat you're looking at when its sidebar redraws; adds AtomCode to its list of agents, not used here), copilot.lua (newer Copilot language server), Neogit (a background Git read is no longer shown), nvim-treesitter (parser updates). Nothing in the config needed changing; Avante's native parts were rebuilt.
- Tools: black 26.12.0 (the config's own copy), tombi 1.11.4 (Mason).
- Already the newest: Neovim 0.12.7, bob, Kulala's core 3.2.1, Codex CLI, Claude Code, the ACP adapters, tree-sitter, kulala-fmt, kulala-ls; no pinned plugin has a newer major version.
- The whole-config test now also runs on a normal machine (it stopped with an error when every Treesitter parser is installed).

### 34. Neovim 0.13.0 (2026-12-09)

- Neovim 0.13.0 works with the whole config; nothing had to be fixed.
- `Esc` in Normal mode now also removes extra cursors (Neovim 0.13 has built-in multiple cursors: `Q` adds or removes one, select lines + `Q` puts one on each line, `zq*` one on every match of the word, `q=` makes them follow your movements, `gQ` brings the last ones back). Neovim's own key for removing them, `Ctrl+L`, moves to the right split here.
- Different from before in Neovim itself: `Q` no longer replays the last recorded macro (use `@@` or `@a`); `ZR` restarts Neovim; `.` after a visual edit repeats on the same kind of text, not the same number of characters; undo puts the cursor back where it was; files changed outside Neovim reload right away.
- Plugins: Avante (inline edit with Codex/Claude could delete the selected code instead of editing it — fixed), Neogit ("push elsewhere" pushes the current branch; better colours in diffs), Gitsigns (folds stay open while staging), Trouble, Oil, Conform, file icons, nvim-treesitter (Go parser from its maintained copy). No config changes needed.

### 35. Restructured, tested and faster start (2026-12-14)

Why: the parts written by AI tools had grown without tests, and some plugins loaded at every start without being
needed. Goal: a structure that is easy to maintain, proof that nothing changed by accident, and rules any AI tool
follows from now on.

- **Faster start** (Mac, median of 7 starts): `nvim` 103 → 74 ms, `nvim file` 172 → 151 ms, `nvim .` 121 → 90 ms;
  the start screen loads 23 plugins instead of 34.
  - Indent guides, folds (ufo), word highlighting (illuminate) and TODO highlighting waited for `BufEnter`, which
    also fires for the start screen and neo-tree, so they loaded at every start. They now load when a file is opened
    or created. Checked: they work the same on a file given at start, opened later, and restored by a session.
    (gitsigns got the same change, but still loads at start: barbar needs it for its git signs.)
  - auto-session loaded Telescope at startup (and with it nvim-dap, Trouble and three extensions) only to offer
    `:Telescope session-lens`. Telescope now loads when you first use it; `:AutoSession search` still opens the
    session picker. `:Telescope session-lens` works only after Telescope was loaded once.
- **Tools:** `:ToolsInstall` now installs the config's own copy of every tool, even when Mason or the system has one
  (before, only `:ToolsInstallAll` did that). `:ToolsInstallMissing` installs only tools found nowhere (what
  `:ToolsInstall` did before). In `:Tools`: `I` installs all ours, `M` installs missing ones. `:checkhealth
alexander.tools` warns when a tool still uses Mason's or the system's copy. Mason stays the second choice for quick
  installs.
- **Safer updates:** an npm or GitHub tool is installed next to the working copy and swapped in only when complete, so
  a failed update never breaks the tool. On Windows, updating a tool that is running (an open language server) now
  reports "is it running?" and keeps the old copy; before, it claimed success while the old copy stayed.
- **Windows:** file references in AI chats with Windows paths (`C:\proj\a.lua:12`) open now; before, they were never
  found.
- **Formatting:** every file type has one formatter, also in Neovim (`<leader>fm`): Markdown and YAML now through
  prettier (120 columns, `.prettierrc.json`). All files of the config are formatted. The Kulala demo's request titles
  were replaced by their names (that's how kulala-fmt formats).
- **Code structure** (no change in behaviour): local AI is now a folder of small files (`plugins/ai/local_ai/`) instead
  of one 793-line file; the tool installer and local AI share one JSON helper (`lua/alexander/util/json.lua`).
- **Tests** (`.github/`): offline unit tests for all AI-written code (every line covered), a "break test" that proves
  the tests notice mistakes, a startup test (which plugins load, do the file plugins work), and a snapshot tool to
  compare the whole config before and after a change. The whole-config test no longer installs tools on your own
  machine (only on GitHub's test machines).
- **Smaller things you asked for:** every key description starts with a capital letter now (which-key showed half of
  them lower-case); `illuminate/init.lua` returns a list like your other plugin files; nvim-dap is no longer a
  Telescope dependency (Telescope's docs only show it as an example extension; it was loaded with every first Telescope
  use) and has its own small spec (`nvim-dap/`) so it stays installed. Trouble stays a Telescope dependency: your
  Telescope settings use it (`Ctrl+T`).
- **Rules:** `AGENTS.md` now holds only the rules (structure, your plugin style, where AI code goes, how plugins should
  load, formatting, tests, docs), for any AI tool. Today's state and open ideas moved to the new `STATUS.md`.
- **Bugs found and fixed** (with your OK): a folder reference in an AI chat counted as a file while a file inside it
  was open (it would have opened the folder); `:LocalAI host` stopped with an error if Neovim's state folder couldn't be
  created; `NVIM_TS_PARSERS` (test machines only) kept an empty name for a double comma.
- **PowerShell (`.ps1`):** a language server (problems, completion, hover: PowerShell Editor Services) and formatting
  with `<leader>fm` (PSScriptAnalyzer, the official formatter). Both come from the config's own installer: the new tools
  `pwsh` (PowerShell 7) and `powershell-editor-services`. The server starts only where pwsh is installed.
  `build-windows.ps1` is formatted (`} else {` → `}` + `else {` on the next line: PowerShell's default style).
  PowerShell 7 is also installed on your Mac with Homebrew, for the terminal.
- **Runaway test processes (fixed):** while you were away, test processes kept your Mac at 100% CPU for over an hour.
  Cause: the break test ran each test as Neovim → sealed Neovim; when a deliberate mistake caused an endless loop, the
  time limit stopped only the outer process, the inner one kept looping without a parent, and such orphans piled up;
  stopping the break test didn't touch them. Fix: every test program now has a watchdog (`.github/watchdog.lua`): it
  stops itself and everything it started as soon as its caller is gone or its time limit passes, also inside endless
  loops. Tested: endless loop, hung wait, started program, dead caller, and the break test killed mid-run: no process
  left within seconds. Parallel break tests run under one supervising process (`mutate.lua --all`), never a shell job
  runner, with a 30-second limit per test run.
  - A second cause showed up in the next full run (two more orphans, killed at once): the watchdog noticed its caller was
    gone, but Neovim's normal exit doesn't end the process when it is called from inside a running callback, so the
    loop went on. The watchdog now ends its process directly. Re-tested every case plus the exact mistake that leaked
    (9 endless loops in one file): 0 processes left. A test helper program that could stay open after a failed command
    now always ends.
- **Side effects of testing, cleaned up:** some test runs wrote into your real Neovim folders before the tests were
  sealed: fake tools and log lines in the tools folder, two sessions for the test folders, compiled-Lua cache files,
  and barbar's list of recently closed buffers (its earlier entries are lost; it's only a cache). Everything else was
  moved to `~/nvim-backups/2026-12-14-test-leftovers/`; all tests now run sealed.

### 36. Everything updated (2026-12-14)

- **Plugins** (14): alpha (fix for Neovim 0.13), CodeCompanion 20.6.0 (new features only), conform, copilot.lua (newer
  Copilot server), fzf-lua, gitsigns (no longer supports the old Neovim 0.11; 0.12 and 0.13 are fine), Kulala, Neogit,
  nvim-dap, nvim-lint, nvim-lspconfig, nvim-treesitter (Go, Swift, Scala, Erlang, Perl and VHDL parsers rebuilt),
  file icons, Oil (works with Neovim 0.13's own folder browser). No config changes needed. No pinned plugin has a new
  major version (blink.cmp 2.0 isn't released; neo-tree has no v4 branch). Barbar stays on your local fork.
- **Tools** (the config's own copies): prettier 3.10.3, lua-language-server 3.19.4, stylua 2.7.0, deno 2.9.9, hadolint
  2.16.1, rust-analyzer 2026-12-14, typos-lsp 0.1.59, tombi 1.12.0. stylua 2.7 wraps a few long lines differently: all
  Lua files reformatted (layout only). Deno and stylua now publish native Windows ARM builds: the Surface gets those
  instead of the Intel ones.
- **Mason** (second choice, not used while our copies exist): black, deno, hadolint, prettier, rust-analyzer, tombi,
  typos-lsp updated.
- **Kulala's core program** 3.2.1 → 3.2.4 (the version the updated plugin expects). **fzf** 0.76.0 and **codex-acp**
  2.15.0 (Codex in Avante/CodeCompanion) updated; Neovim 0.13.0, Rust, tree-sitter, Codex, Claude Code and
  claude-agent-acp were already current.
- Tested after the update: unit tests, startup test and the whole-config test pass (0 warnings).

### 37. Cleanup you decided on (2026-12-14)

- **diffview → diffview+**: Neogit's diff view now comes from the maintained fork (`dlyongemallo/diffview-plus.nvim`,
  release v0.40; the original had no change since Aug 2024). Same commands; Neogit's integration works unchanged
  (tested: `:DiffviewOpen`).
- **Switched off, still installed**: fzf-lua, mcphub, nvim-dap — installed but never configured (mcphub loaded with
  every CodeCompanion start without doing anything). Each comes back by removing its `cond = false` once configured.
- **Own folders** for LuaSnip, nvim-autopairs and lspkind (they were in the folder of the disabled nvim-cmp; blink.cmp
  uses them). Their settings didn't change.
- **nvim-cmp removed** (nvim-cmp, its six sources, copilot-cmp), replaced since October by blink.cmp. Backup of every
  file, the exact versions and the downloaded plugin folders, with how to restore: `~/nvim-backups/2026-12-14-nvim-cmp/`.
  Completion checked afterwards: blink.cmp, LuaSnip snippets, auto-closing brackets, Copilot.
- **Decided against**: snacks.nvim (none of its parts would fully replace your setup with a gain) and, for now,
  sidekick.nvim (noted in `STATUS.md` as an option for Copilot's next-edit suggestions). Comment.nvim stays: it can
  comment part of a line, which Neovim's built-in `gc` can't. nvim-ufo stays too: Neovim's own folding was tested
  against it and isn't the same (indentation folds leave out the header line; nested callbacks lose a fold level).

### 38. Fixes after the first test on the Surface's Ubuntu (2026-12-14)

- **PowerShell didn't start on Ubuntu**, so `<leader>fm` on a `.ps1` file did nothing (without an error) and the
  PowerShell language server crashed. Cause: PowerShell needs the system package `libicu`, which isn't installed there.
  Our copy now runs without it (a setting only for this tool, only on Linux); nothing to install with `sudo`.
- **`:checkhealth alexander.tools` no longer asks for something impossible**: circom-lsp has no build for Linux on ARM,
  so using the system's copy there is now shown as information, not as a warning.
- **Tests leave nothing running, also not what a plugin started**: on Ubuntu, Copilot's own download kept running after a
  test had ended. Every test now stops everything its Neovim started, however the test ends.
- The whole-config test now really formats a PowerShell file and waits for its language server, so a PowerShell that
  can't start is found by the test.

### 39. Fixes after the first test on Windows (2026-12-14)

- **`.ps1` files with mixed line ends are formatted too.** Windows programs can leave a file in which some lines end the
  Windows way and some the Unix way. The PowerShell formatter refused those; now they come out with one kind.
- **Formatting `.ps1` files gets more time**, because PowerShell starts slowly (0.8 s on the Surface's Ubuntu) and
  formatting gave up after 1 second. The limit for `.ps1` files is now 15 seconds; other files are unchanged.
- **The PowerShell language server always stops with Neovim.** On Windows it kept running after Neovim had closed, and
  on the Mac and Ubuntu it sometimes ignored Neovim's request to stop (most often right after it had started). Now Neovim
  waits for it at most 1 second, then stops it by force. Quitting usually takes about 0.2 s longer; right after the
  server has started, the whole second.
- **Avante's Codex and Claude chats work on Windows.** There Avante couldn't find the programs npm installs
  ("program not found"); it now gets their full path. CodeCompanion's chats already worked.
- **The whole-config test really reads `:checkhealth` again.** Since Neovim 0.13 that page is filled in the background,
  and the test read it while it was still empty. So its "0 warnings" since the 0.13 update said nothing about
  `:checkhealth`. It now waits for the page and fails if a part is missing.
- **The startup test works with Windows' data folder** (`nvim-data`, not `nvim`). Without it Neovim found no plugins
  there, and the test hung for 10 minutes. A Neovim that gets stuck is now reported after a minute.
- `:checkhealth alexander.tools` no longer asks for ImageMagick on Windows, where pictures in Neovim aren't supported.
- Four unit tests expected the Mac's line ends and paths; they now also fit Windows.

### 40. Python finds a project's packages; format errors are always shown (2026-12-15)

- **Python: packages from a project's own virtual environment are found.** The Python language server looked only at the
  `python` command of the computer, so in a project with its own `.venv` (or `venv`) every installed package was marked
  "could not be resolved", on the Mac too, unless the environment was activated before starting Neovim. Now the
  project's environment is used by itself. An activated environment still goes first, and
  `:LspPyrightSetPythonPath <path>` still changes it by hand.
- **`<leader>fm` always says why it didn't format.** Until now only "Formatter failed" was shown, and only the first
  time: while a formatter kept failing, pressing the key again did nothing without a word. Now every press shows the
  formatter's own message (for example the line it can't read), also when there is no formatter for the file. One case
  still shows nothing: a formatter that crashes without an error code (the plugin takes that for success).

### 41. The Surface gets the config through git (2026-12-16)

- The config is no longer copied to the Surface by hand: it's committed on the Mac, pushed to GitHub and pulled on Ubuntu
  and Windows. A new file, `.gitattributes`, makes git keep the same line ends on every system; without it, git on
  Windows could change 176 of the 177 files.
- The automatic tests on GitHub work again: GitHub had removed a program (`unzip`) that they used to unpack Neovim.

### 42. Everything updated after the Mac reinstall (2026-12-27)

- **Plugins** (20): Avante, catppuccin, CodeCompanion 20.7.0, copilot.lua, gitsigns (new continuous patch view),
  grug-far, Kulala, lazy.nvim, lazydev, mini.icons, Neogit (fix: dropping stashes could lose data), nvim-autopairs,
  nvim-lspconfig, nvim-treesitter (66 parsers rebuilt, among them Vim, comments and SCSS, which switched to new
  grammars), treesitter-context, treesitter-textobjects, file icons, promise-async (used by folding), render-markdown,
  vim-dadbod-ui. No pinned plugin has a new major version. Barbar stays on your local fork.
- **One settings change:** Avante now marks its "thinking" part with a `[!THOUGHT]` line. render-markdown now knows that
  marker (the setting Avante's README recommends), so it still shows as "Thought content 🤔" instead of the raw text.
  Opening a Markdown file still doesn't load Avante.
- **Tools:** the config's own copies were already the newest; Mason has nothing installed on this Mac. Neovim 0.13.0,
  Codex, Claude Code and the ACP programs were current.
- **After the reinstall:** Kulala's core program (3.2.4) was downloaded again with your saved license token, and image.nvim
  was installed. Old history you didn't need went to the Trash: 4 unsaved-work files from the old account name, undo
  history of 153 files that no longer exist, the old recent-files database (v1) and 76 empty Harpoon lists.
- Tested after the update: unit tests, startup test and the whole-config test pass (0 warnings).
