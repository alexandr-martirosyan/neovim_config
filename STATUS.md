# Status

Where the config stands, what is waiting for the owner, and ideas that were offered but not decided. Update it with
every change. Rules are in `AGENTS.md`; how everything works is in `CONFIG_GUIDE.md`.

## State (2026-12-27)

- **Mac reinstalled 2026-12-26** (new account name); config, plugins, tools and
  history restored and checked (MIGRATION_NOTES 8zl). CHANGELOG 42 (update of 2026-12-27) is **not committed yet**.

- Config: `~/.config/nvim`, branch `main` (the only branch). CHANGELOG sections 30–41 were committed and
  pushed on 2026-12-16; the Surface gets them through git. `lazy-lock.json` is tracked.
- Neovim **0.13.0** via bob on the Mac and Ubuntu (WSL), via winget on Windows. bob 4.x on macOS defaults to
  `~/Library/Application Support/bob`; its `config.json` there points it at `~/.local/share/bob` (that's what PATH
  uses). 0.12.7 stays installed for rollback (Windows: `%USERPROFILE%\Setup-Temp\neovim-0.12.7`).
- Completion: **blink.cmp** (`1.*`, v2 is unreleased/breaking). The nvim-cmp family was removed
  on 2026-12-14 (backup in `~/nvim-backups/`).
- Colorscheme: catppuccin-macchiato with `auto_integrations = false` and the pre-update integration list pinned
  (Barbar slanted separators). Thick grey window separators (`fillchars`, `WinSeparator` and `NeoTreeWinSeparator` =
  `#6e738d`).
- Database: **vim-dadbod-ui** (`<leader>db`), nvim-dbee `cond = false`. Connections are in
  `~/.local/share/nvim/db_ui/connections.json` (credentials, mode 0600 — never print URLs).
- AI: Codex and Claude through ACP (`<leader>ia…` Avante, `<leader>ic…` CodeCompanion), Avante's ChatGPT login,
  local AI servers (`:LocalAI`). Both Avante changes of its default behaviour (local providers list only loaded
  models; every model picker asks for a fresh list) carry NOTE comments saying how to undo them.
- Tools: every tool in `lua/alexander/tools/list.lua` is the config's own copy on the Mac.
- Removed only on the owner's request so far: CopilotChat, copilot-lsp, popup.nvim, bufferline, luafilesystem,
  mini.pick, telescope-media-files, nvim-cmp + its sources + copilot-cmp (2026-12-14).

## Owner's decisions of 2026-12-14 (all done)

1. ~~diffview → maintained fork~~ **done**: `dlyongemallo/diffview-plus.nvim` v0.40 (renamed fork, same `diffview` module), tested with Neogit.
2. ~~Disable fzf-lua, mcphub, nvim-dap~~ **done** (`cond = false`, still installed; checked they no longer load).
3. ~~Own folders for LuaSnip / nvim-autopairs~~ **done** (+ lspkind): `plugins/LuaSnip`, `plugins/nvim-autopairs`,
   `plugins/lspkind`; specs unchanged (snapshot checked).
4. ~~Remove the nvim-cmp family~~ **done**: backup (files, lock entries, plugin folders, restore notes) in
   `~/nvim-backups/2026-12-14-nvim-cmp/`; completion checked (blink, LuaSnip, autopairs, Copilot).
5. snacks.nvim: **decided no** (2026-12-14). No part fully replaces the owner's setup with a gain (Telescope known
   and maintained; toggleterm opened four ways; illuminate also works without LSP; the own big-file protection does
   more than snacks.bigfile; alpha/ibl/notify/lazygit maintained). Don't suggest it again unless something changes.
6. sidekick.nvim: **not now** — see Open ideas.
7. ~~nvim-ufo~~ **kept** (tested 2026-12-14: Neovim's own folding gave identical folds in 7 of 9 file types, but
   (a) indentation folds don't include the header line, and (b) only one fold can start per line, so nested callbacks
   like `each(x, function() … end)` lose a level). Not a full replacement → owner's rule: keep ufo.
8. **Everything above is done and tested on all three** (2026-12-16, commit `7dd6c0c`): unit 169 passed (100%), startup and
   config tests ALL PASSED with 0 warnings on the Mac, Ubuntu and Windows; `tools-test` passed on GitHub (Windows x64 and
   ARM). The Surface's config folders are git clones now (AGENTS.md, Machines). Windows got the `python` command (uv,
   3.15.2), a GitHub login and git name/e-mail; pushing from there was only tested with `--dry-run`.
   - Not tested: AI chats beyond one question each (follow-up, file edit, permission prompt).
   - Windows has no `update_all`: codex, codex-acp and claude-agent-acp need `npm install -g <package>@latest` there.
   - Backups kept: `~/nvim-backups/` (Mac); `nvim-config-before-…` in `~` (Ubuntu) and `%USERPROFILE%\Setup-Temp`
     (Windows). The transfer folders and working copy on the Mac are deleted.

- Comment.nvim stays (it comments part of a line; built-in gc can't) — decided, don't suggest removing it again.

## Waiting for the owner

- Commit and push CHANGELOG 42 (plugin update of 2026-12-27), then the Surface pulls it (`git restore lazy-lock.json`
  first; new plugin versions → `Lazy! restore`).
- Recent files (`<leader>fr`) still list the old account's paths: run `:FrecencyValidate!` and choose "Yes" (or ask the
  assistant to do it while Neovim is closed).
- Should `<leader>iam` open the ACP agent's model list when the current provider is Codex or Claude? (asked
  2026-12-09, no answer yet).
- **Dimming trial:** Catppuccin `dim_inactive` (10%) is on and colorful-winsep is `cond = false` (comments say
  "TEMPORARY"). Owner: keep it for now; do **not** remove winsep.
- Not yet tried by the owner in real use (tested headless/pty by the assistant): neo-tree proportional layout
  (`neo-tree/keep-layout.lua`), `nvim .` stray-buffer fix, start screen (Alpha), big-file protection,
  treesitter-textobjects, grug-far, treesitter-context (`<leader>tc`), auto-session, vim-dadbod-ui, code lens
  (`<leader>lc`), `<leader>sD`/`<leader>sS`, Harpoon on `<leader>ja`/`jj`, local AI with a real server, Claude in
  Neovim (needs `claude auth login --claudeai` once in iTerm2; if a plugin rejects the CLI login, fall back to
  `claude setup-token` stored in the macOS Keychain and read through CodeCompanion's `cmd:` env value — never write
  the token into a file).
- Verified by the owner: Oil float border, separators, neo-tree thick separator, Kulala (license token works; again
  after the reinstall, 2026-12-27), image.nvim (Sixel in iTerm2), the Cmd/Ctrl swap after the reinstall.
- Databases: container `stack-overflow-db` (port 55008) runs in Docker Desktop. Connection `live-bootcamp-docker-db`
  (localhost:5432) has no matching container (`ps-db` exists but publishes no port) — ask before touching it.
- The public test branch `tools-installer-test` and the GitHub workflows: suggestions given 2026-12-14 (CHANGELOG 35),
  waiting for the owner's decision; same for the plugin-style suggestions.
- PowerShell support (2026-12-14) not yet tried by the owner: `.ps1` language server and `<leader>fm` formatting; on
  Windows/Ubuntu it needs `:ToolsInstall pwsh powershell-editor-services` (done by the Surface sync).

## Open ideas (offered, not decided — don't do without asking)

- **sidekick.nvim** (folke) — the owner may want it later. Adds Copilot "Next Edit Suggestions" (Copilot proposes the
  next change anywhere in the file, shown as a small diff, accepted with one key) and a panel for AI command-line tools
  (overlaps CodeCompanion's CLI). It doesn't replace copilot.lua's inline suggestions; it would be added next to it.
  Uses GitHub's official Copilot language server (would get a recipe in the tool installer). Since Neovim 0.12,
  `vim.lsp.inline_completion` can also show Copilot's inline suggestions without any plugin.

- Barbar fork `~/projects/lua/barbar.nvim`: upstream merged locally into `configurable-filename-depth` (merge commit
  3aa77e1), pushed; the config's fallback `commit` pin is 3aa77e1 (set by the owner). Upstream PR
  romgrk/barbar.nvim#661 awaits review.
- Per-window buffer tabs (custom winbar feature) — owner said not now.
- Avante's built-in subscription logins (ChatGPT / Claude / Copilot) and auto-suggestions: see
  `AVANTE_BUILTIN_LOGINS.md`. Don't enable without asking.
- blink.cmp v2 migration once 2.0.0 is released (needs blink.lib, local Rust build).
- Copilot next-edit suggestions via folke/sidekick.nvim (would replace copilot.lua with the native Copilot language
  server).
- fzf-lua, mcphub, nvim-dap are enabled with `TODO:` notes (configure later).
- Built-in `<C-]>` can hit a 1 s LSP timeout on the first lookup of a session; the owner chose to keep the built-in
  (an alternative mapping is commented out in `lspconfig/init.lua`).
- Font: Fira Code 6.2 is current, but its Nerd Fonts patch is 3.2.1; latest is 3.5.1
  (`brew install --cask font-fira-code-nerd-font`). Alternatives discussed: Maple Mono, Monaspace.
- Making the Mac's model server reachable from the Surface (owner's decision).

## tmux (separate app, set up 2026-10-13)

See `TMUX_PLAN.md` § Final state. Its files live outside this repo (`~/.tmux.conf`,
`~/.tmux/scripts/tmux-project.sh`); the owner types most tmux config themselves (to learn it), the assistant may edit
it when asked. tmux 3.8, prefix **Ctrl+\\**, splits `prefix s/d/S/D`, panes `prefix h/j/k/l`, smart-splits
`Ctrl+h/j/k/l` + `Ctrl+Shift+h/j/k/l` (bound as `C-S-H` etc.), windows Alt+Shift+h/l and sessions Alt+Shift+j/k
without prefix (bound in three spellings; iTerm2 with extended keys sends `ESC[27;4;72~` = `M-S-H`), Catppuccin
macchiato, resurrect (manual), which-key `prefix Space`, LazyGit popup `prefix g`, project switcher `prefix f`. Not
applied (owner's choice): `@resurrect-processes '"~nvim->nvim"'` (bob's launcher starts the real nvim as a child, so
resurrect saves `…/v0.12.x/bin/nvim`). Images in Neovim inside tmux: known limitation (tmux drops them on redraw).
Yazi works in tmux. Key debugging: `tmux -vv -L keydebug new` in a non-tmux tab, then grep `extended key` in
tmux-server-*.log.
