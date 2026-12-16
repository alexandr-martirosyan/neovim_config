# Rules for AI assistants working on this Neovim config

These are the owner's rules. Read them before changing anything; they change rarely. Today's state, what is waiting
for the owner and open ideas are in `STATUS.md`. How the config works (every plugin, key, feature and file) is in
`CONFIG_GUIDE.md`. History: `CHANGELOG.md` (plain language, numbered sections) and `MIGRATION_NOTES.md` (technical).

## Working with the owner

- Explain in plain language, step by step; the owner often replies inline to parts of a message.
- Never lower the quality of the work to save tokens or usage. Near a limit: save the state, say what is done and
  what is left, and stop.
- Ask before outward actions: pushing to GitHub, installing system software, downloading, committing.
- Keep behaviour the same unless the owner agreed to a change. A bug found on the way is reported first, then fixed.
- Say plainly what was not tested.
- Terminal: iTerm2 with Cmd and Ctrl swapped (physical Cmd sends Ctrl). Write keys as `Ctrl+…` / `<C-…>`.

## Structure

```
init.lua                      → require("alexander")
lua/alexander/init.lua        startup order: options, tool installer setup, autocmds, commands, mappings, lazy
lua/alexander/configs/        the owner's editor settings (options, autocmds, mappings, lazy setup)
lua/alexander/plugins/<name>/ one folder per plugin (or group: ai/, diagnostics/, colorschemes/, …)
lua/alexander/tools/          the config's own tool installer (AI-written feature, see below)
lua/alexander/util/           small helpers shared by the config's own features (json.lua)
.github/                      tests (unit-test/, config-test/, tools-test/, snapshot/) and CI workflows
```

- **Do not restructure folders or merge files.** Never move the owner's files. If one of the owner's files would be
  better split, propose it (which file, why, how) and wait for a yes for each file.
- **Never remove a plugin unless asked.** Unused → `cond = false` (stays installed). Shared dependencies keep their
  own folder; each consumer lists them in `dependencies`.
- lazy imports only `lua/alexander/plugins/*` (top level). Anything nested deeper is plain Lua, not a spec.

## The owner's plugin style (keep it exactly)

Every plugin folder has two files:

- `plugins/<name>/init.lua`: the lazy spec(s) only. It requires the config module and returns a list of specs:

  ```lua
  local oil = require("alexander.plugins.oil.oil")

  local M = {
  	{
  		"stevearc/oil.nvim",
  		cmd = { "Oil" },
  		dependencies = { ... },
  		opts = oil.opts,
  		keys = oil.keys,
  	},
  }

  return M
  ```

- `plugins/<name>/<name>.lua`: `local M = {}`, then `M.opts = { … }`, `M.config = function(_, opts) … end` when
  needed, `M.keys = { { "<lhs>", <rhs>, mode = "n", desc = "…" }, … }`, `return M`.
- Plugin keys live in `M.keys` (so a key loads its plugin); core keys live in `configs/mappings.lua`.
- Visual-mode keys use mode `"x"` (not `"v"`), so they don't fire in snippet Select mode.
- Keep the owner's comments and commented-out code. To change a value, comment out the old line with a note
  (`-- event = "BufEnter", -- your original`), then explain the new one. To disable a mapping, comment it out with
  a note.
- Helpers an AI adds for one plugin go into that plugin's `<name>.lua` as `M.<function>` with a comment saying why;
  a large one gets its own file in the plugin folder (`neo-tree/keep-layout.lua`, `ai/avante/file_reference.lua`).

## Where AI-written code goes

- **A feature of the config itself** (not a plugin's settings) is a folder with one job per file and an `init.lua`
  that is the only interface the rest of the config uses: `lua/alexander/tools/` (tool installer),
  `lua/alexander/plugins/ai/local_ai/` (local AI servers for Avante and CodeCompanion; it lives under `ai/` because it
  builds settings for those plugins). Each folder's `init.lua` lists its files and their jobs.
- Code that talks to the network or runs programs sits in one replaceable place (`local_ai/models.lua`'s
  `get_json`, `tools/util.lua`'s `run`), so tests can use fakes.
- Code shared by two features goes into `lua/alexander/util/` (no copies of the same helper).
- No dead code: nothing is exported that nothing uses.

## Loading plugins (lazy.nvim)

- Follow the plugin's own docs first (`lazy = false`, `event = "VeryLazy"`, … as its README says).
- Plugins that work on file buffers load on `{ "BufReadPost", "BufNewFile" }` (`BufReadPre` for language servers and
  linters). Not `BufEnter`: it also fires for the start screen, neo-tree and other non-file buffers, so the plugin
  loads at every start.
- UI plugins that aren't needed for the first screen: `VeryLazy`. Commands, keys and file types load the rest.
- A plugin that loads at startup must not load others it doesn't need then (a dependency loads with it; a
  `require` from a startup plugin loads the required plugin at once).
- After changing how a plugin loads: run the startup test (Tests, 4). It checks which plugins load for `nvim`,
  `nvim <file>` and `nvim .`, and that the file plugins work on a file opened at start, later, or restored by a session.
  Add a plugin to its lists when it must not load at start. For timing, compare medians of several starts in a real
  terminal (MIGRATION_NOTES 8ze).

## Versions

- Always the newest. No version pin unless the plugin's docs require one; then a comment on the pin says to check for a
  newer major version/branch on every update and migrate (also check pinned majors lazy's update check can't see).
- Otherwise: the plugin's own docs; else the owner's original setting; else the default branch
  (`defaults.version = false`). Exception: docs say "release" but the last release is stale while main is actively
  fixed → follow main (telescope, telescope-frecency, lazydev). blink.cmp stays `1.*`.

## Tools (language servers, formatters, linters)

- Installed by the config's own installer (`lua/alexander/tools`, recipes in `list.lua`) into
  `stdpath("data")/tools`, never globally, never with sudo, never automatically. Search path: ours → Mason → system.
- Every tool the config uses has a recipe and should be our own copy (`:ToolsInstall`; `:checkhealth
alexander.tools` warns otherwise). Mason stays for browsing and quick tries; a tool worth keeping gets a recipe.
- Sources: npm, PyPI through uv, official GitHub releases (newest; nothing compiled). Never pin older versions.
  New tool → a recipe in `list.lua` (check file names against the real release).

## AI and local AI

- Only Codex and Claude (subscriptions, through ACP) plus Avante's own ChatGPT login. No Ollama (owner's choice).
- Local AI servers: `plugins/ai/local_ai/`. Hosts are in the git-ignored `local-ai.json` in the config folder. No
  per-device settings and nothing outside the config folder; a fresh copy must work without settings. Never put host
  names, links or keys into tracked files. Never load a model on a server to test (use fake servers).
- Changes to plugins' default behaviour carry a `NOTE:` comment in the code and a note in the docs saying how to undo
  them.

## Secrets

- Never print or write into files: database connection URLs (`~/.local/share/nvim/db_ui/connections.json`), tokens
  (Kulala license, Claude OAuth), API keys, `local-ai.json` contents.

## Formatting

One formatter per file type, for every file in the config, also set up in Neovim (`<leader>fm`):

| Files                  | Formatter                                          | Settings                                          |
| ---------------------- | -------------------------------------------------- | ------------------------------------------------- |
| `.lua`                 | stylua                                             | `.stylua.toml` (tabs, 120 columns)                |
| `.md`, `.json`, `.yml` | prettier                                           | `.prettierrc.json`                                |
| `.toml`                | tombi                                              | defaults                                          |
| `.http`                | kulala-fmt                                         | defaults                                          |
| `.ps1`                 | PSScriptAnalyzer (`Invoke-Formatter`, run by pwsh) | defaults (same as the PowerShell language server) |

`lazy-lock.json` is written by lazy.nvim in its own format; don't format it.

## Tests (run before reporting a change)

1. **Unit tests** (offline, seconds): `nvim --headless -u NONE -i NONE -n -l .github/unit-test/run.lua --coverage`.
   All pass; every file listed in `run.lua`'s COVERED stays at 100% of its lines. New logic gets tests.
2. **Do the tests catch mistakes?** For changed AI-written files:
   `nvim --headless -u NONE -i NONE -n -l .github/unit-test/mutate.lua <file> <spec-filter>`. A change that isn't
   caught is a missing test, wording only (messages and prompts are not pinned by tests), or a change that makes no
   difference (MIGRATION_NOTES 8ze lists the kinds). Settings values (plugin options, keys) are checked by the
   snapshot (3), not by unit tests.
3. **Behaviour snapshot** for changes outside one feature: `.github/snapshot/snapshot.lua` before and after (see its
   header); every difference must be intended.
4. **Startup test** after changing how plugins load: `nvim --headless -u NONE -i NONE -n -l
.github/startup-test/run.lua` → `ALL PASSED`.
5. **Whole config**: `nvim --headless -c "luafile .github/config-test/run.lua"` → `ALL PASSED`, 0 warnings. On your
   own machine it changes nothing (tools are only installed on CI machines).
6. UI-only behaviour: Neovim in a pseudo-terminal (see Testing tips).

**No process may outlive its test.** Every test program uses `.github/watchdog.lua`: it stops itself and every
process it started when its caller is gone or its time limit passes (a hung test, an endless loop from the break test,
an interrupted session). Never run tests through a shell job runner (`xargs -P`, background `&` loops): use
`mutate.lua --all` for parallel break tests. Before finishing (also when stopping early), check that no test process is
left (`pgrep -lf nvim`). Once, orphaned test processes ran at 100% CPU for over an hour (MIGRATION_NOTES 8ze).

**Tests never touch the owner's real files.** The unit tests seal themselves (temporary home and XDG folders); the
startup test uses temporary state/cache and its own data folder without the owner's sessions. Anything new that starts
Neovim with this config must do the same: a test once wrote fake tools into the real tools folder, sessions into the
real sessions folder and entries into barbar's cache (MIGRATION_NOTES 8ze). Headless Neovim never saves sessions; a
Neovim with a screen (pty) does.

Testing tips:

- Headless: `nvim --headless -c "luafile probe.lua"` with deferred functions writing results to a file.
- `--listen` sockets are blocked by the sandbox (and macOS limits socket paths to ~104 chars).
- Alpha skips the dashboard when `v:argv` contains `-c`; read the rendered screen to test it.
- image.nvim has `cond` based on the terminal: run `lazy.update()` with `TERM_PROGRAM=iTerm.app`.
- lazy plugin names differ from repo names (`window-picker`, `catppuccin`); a wrong name in
  `lazy.update({ plugins = … })` silently updates nothing.
- Nerd Font icons in the private-use range (U+E000–U+F8FF) can be dropped when an assistant writes a file. Write them
  by code point (e.g. Python `"\uf113"`) and check the bytes afterwards.
- Waiting for a background run: wait on its process id (`while kill -0 <pid>`) or its result file, never
  `pgrep -f "<text>"` (the waiting shell's own command line contains the text, so the loop never ends).
- `kulala-fmt format/check` from the command line leaves a `kulala-core --daemon` running: stop it afterwards.
- tmux image behaviour: see MIGRATION_NOTES 8r (a pty that answers tmux's queries like iTerm2 gets images).

## Docs (with every change)

- `CHANGELOG.md`: a new dated section in plain language: what changed for the owner and why.
- `MIGRATION_NOTES.md`: technical details, tests run and their results.
- `CONFIG_GUIDE.md`: keep it current (plugins, keys, options, features, files) and update its snapshot line.
- `STATUS.md`: what is waiting for the owner, open ideas, what changed in the state.

## Machines

- The Mac, and a Surface Pro (Windows on ARM + WSL Ubuntu). The config must be identical on all three; each keeps its
  own `local-ai.json`. After `Lazy` runs on Windows, `lazy-lock.json` gains a barbar line: restore the Mac's copy.
- Never change the Surface yourself. The Surface gets the config through git (owner's choice, 2026-12-16): when everything
  is done and tested on the Mac, ask the owner for OK to commit and push (the GitHub repository is **public**: check the
  changes for secrets and private names first), then ask the Surface's Claude session to pull and test on Ubuntu and
  Windows. No copied packages any more.
- Ubuntu uses the SSH address of the repository, Windows the HTTPS one (no GitHub login there: pulling works, pushing
  doesn't). Changes are made and pushed on the Mac.
- `.gitattributes` keeps the line ends the same everywhere; without it git on Windows changes nearly every file. Check
  after a pull: `git status` is clean, and `git rev-parse HEAD` is the same on all three.
- On the Surface, lazy adds a barbar line to `lazy-lock.json`; `git restore lazy-lock.json` before pulling.
- When the synced lock file contains new plugins: run `Lazy! restore`, `git restore lazy-lock.json`, and run
  `Lazy! restore` a second time (the first run installs the new ones and overwrites the lock with the old versions).
- tmux is a separate app: never put its config into, or link it to, this folder. Keep Neovim settings in this folder;
  never connect them to the zsh files.
