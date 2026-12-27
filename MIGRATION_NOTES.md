# Neovim migration notes

> **Historical record.** Sections are kept in the order the work happened; later sections override
> earlier ones (e.g. section 8j replaces the version policy of 8d, removed plugins mentioned early on are
> gone). The current state and rules are in `AGENTS.md`.

This document is a technical handoff for future maintainers and AI assistants. `CHANGELOG.md` explains changes in terms of editor behavior. Entries below are maintained as each conceptual change is implemented, including corrections made during validation.

## Scope and invariants

- Preserve the current folder layout and the existing separate `init.lua` spec and configuration modules. Plugin keys may move into their own existing modules.
- Do not delete unused plugin declarations, dependency declarations, or configuration files. Disable unused components using `cond = false`; retain shared dependency configuration in its own folder.
- Keep nvim-cmp, Telescope, Oil, Neo-tree, the local Barbar fork, UFO, Noice, Dbee, all existing AI frontends, Catppuccin Macchiato, manual formatting, Black/Flake8, Rust Clippy, and current Codex/Ollama provider choices.
- Optional Snacks, Ruff, and AI consolidation proposals are outside this implementation (Blink was later migrated at the user's request; see 8b).
- Preserve the user's changes that existed before this task. No commit or push is requested. Do not modify the separate local Barbar repository.
- Use a bounded validation pass, followed only by checks needed to repair actual failures.

## 1. Baseline and recovery

Original branch: `codex/codecompanion-codex-cli`. Working branch: `codex/nvim-plugin-upgrade`.

Backup directory:

`/Users/alexandrmartirosyan/.codex/visualizations/2026/10/11/01a12a68-a4dd-7351-ba8e-1b162d49e23e/nvim-backup-2026-10-11`

- `config-before.tar.gz`: complete configuration directory, including Git metadata, ignored files, the old lockfile, and uncommitted/untracked files.
- `plugins-before.tar.gz`: complete installed Lazy plugins and lazy-rocks directories, including Git repositories and native build artifacts.
- `original-status.txt`, `original-branch.txt`, `original-diff.patch`: original working state.
- `installed-plugins.json`: original plugin paths, HEADs, remotes, and local status.

Rollback must restore both configuration and installed plugin/parser versions; switching branches alone does not restore installed binaries or uncommitted files. Stop Neovim, move the current configuration and plugin directories aside, inspect archive paths with `tar -tzf`, and extract the archives into their recorded parent directories. Do not extract over live plugin directories, since new-version files would remain. Restoring the configuration archive also restores its original Git state. Any parser/state changes made during this migration are documented in later sections.

The prior all-code review and implementation prompt remain in the chat's artifact directory (`nvim-review.md` and `gpt-6-sol-implementation-prompt.md`). Their folder-merging and deletion recommendations are explicitly overridden by the constraints above.

## 2. Startup, autocmds, and mapping ownership

The original `lazy.setup(spec, opts)` call embedded `checker` and `install` inside the spec argument, where they were not manager options. These options now live in the second argument. Options/provider flags and leaders run first in `alexander/init.lua`, followed by named autocmds, diagnostics, core mappings, then Lazy.

101 plugin mappings were moved into `M.keys` tables in 20 existing modules and consumed by their existing specs. No plugin folders or configuration files were merged/moved. This makes key-triggered loading explicit, including CodeCompanion CLI callbacks and UFO fold actions that previously required a plugin during startup. The terminal escape key remains a core mapping. Disabled Winshift retains its key definitions without registering them. LazyDocker retains its disabled configuration/mapping; its broken global shortcut is no longer registered.

`<leader>lr` replaces the global relative-number `<leader>rn` collision. `<leader>rn` stays buffer-local LSP rename. `<leader>pt` now runs supported `TermSelect` rather than the nonexistent Telescope `terms` extension. `<leader>?` now honors the advertised buffer-local WhichKey view. Gitsigns next-hunk description is corrected. CopilotChatReset and MasonReinstallAll are explicit lazy commands.

The `AlexanderEditor` group replaces duplicated ungrouped formatoptions autocmds. `vim.filetype.add` is the only Circom/HTTP registration. ColorScheme restores WinSeparator and Copilot completion highlighting. Diagnostics settings were moved into the already-existing diagnostics command file rather than being reset by an LSP plugin later.

## 3. LSP and formatting ownership

Native `vim.lsp.config` is retained. Settings remain in their existing per-server files, as requested; no `after/lsp` restructuring was done. Mason URLs use `mason-org`. `settings.servers` is an explicit allowlist; `mason-lspconfig.setup` owns activation with `automatic_enable = enabled` and listens for successful installations. Package installation stays manual through MasonInstallAll. The custom Circom server remains behind `settings.enable_circom = false`.

Global completion capabilities come from cmp-nvim-lsp without loading the full completion UI. LspAttach handles user mappings and the existing preference to disable semantic tokens; upstream per-server on_attach/on_init hooks are preserved. Overrides are required only when a file exists, and errors in an existing module are surfaced rather than swallowed by pcall.

LuaLS's misplaced `settings.workspace` and excessive preload overrides are replaced by `settings.Lua.workspace.checkThirdParty = false`; lazydev provides relevant libraries. `denols.lua` wraps the native upstream root callback with a narrow guard for closer Node lockfiles; see the acceptance correction below. The custom Circom callback follows `(bufnr, on_dir)` and resolves package.json/.git or the file's directory.

Mason's custom ensure_installed list remains in settings but is no longer passed as an unsupported Mason option. MasonInstallAll queries the registry when invoked; MasonReinstallAll uses `--force`. Formatter/linter tools remain unchanged, including Black/Flake8 and rustfmt/Clippy. Formatting remains manual; JSX/TSX use the existing Prettier parser overrides. HTTP uses Conform's built-in `kulala-fmt` formatter (see 8a; an interim change wrongly relied on Kulala LSP formatting).

## 4. Completion, disabled components, icons, and terminals

nvim-cmp retains LuaSnip, Copilot, LSP, buffer, path, and lazydev sources. It depends on lspkind and copilot-cmp. Autopairs is a separate InsertEnter spec depending on cmp; the reverse edge is inactive, eliminating recursion while retaining autopairs' own declaration. LSP depends only on cmp-nvim-lsp. Copilot-cmp no longer forces startup loads. Tab preserves menu confirmation and otherwise uses LuaSnip's local expansion/jump predicate; Shift-Tab jumps back. Lazy loaders honor custom snippet paths without empty-path duplicate loads. InsertLeave no longer unlinks snippets.

Unused components use `cond = false`, preserving declarations/configuration and installed files: cmp-nvim-lua, cmp-cmdline, extra Neogit pickers, popup.nvim, nvim-dap, copilot-lsp/NES, and LuaFileSystem. Existing disabled Bufferline/Winshift stay disabled. Shared dependencies still have their own configuration ownership and are listed by consumers.

(Corrected in 8a: mini.icons with its nvim-web-devicons mock is the icon provider again; an interim change made real nvim-web-devicons the provider.) Mini URLs use their canonical nvim-mini organization. No independent local fork edits were made. Barbar's spec uses the local checkout when available and the user's remote fork otherwise.

Scope had an event trigger without setup; `opts = {}` enables its intended tab-local buffers. LazyGit's eager flag is removed, retaining its command and Telescope extension dependencies. Floating terminal height is evaluated at open time, and width calculation falls back to editor dimensions if no UI is attached. The existing terminal IDs and exclusive-tab toggle behavior are preserved.

The lockfile is no longer ignored; runtime logs are ignored instead. Exact plugin targets and build results will be recorded below after upgrades.

## 5. AI links and runtime ownership

The existing Avante file_reference module is now also used by CodeCompanion. Its location is unchanged; this avoids creating a util folder or merging plugin configuration files. References support Markdown links, quoted/backtick paths, proper file URI decoding, :line:column/#Lline targets, CWD/project/file-relative resolution, loaded unsaved files, and clamped cursor positions. Only regular nonfloating editing windows are reused; AI panes, explorers, HTTP result windows, terminals, and dashboards are excluded. If necessary it opens a split; it does not overwrite or discard an unsaved buffer.

CodeCompanion's duplicated window-selection functions were replaced by the shared callback while preserving Ollama, terminal Codex arguments, CLI commands, and all existing user options. The installed @agentclientprotocol/codex-acp source advertises `chat-gpt` (and `chat-gpt-device-code`), not `chatgpt`; both frontends' explicit auth IDs now match. No login or AI request was made. MCPHub remains declared but disabled because neither setup nor CodeCompanion extension wiring exists; native MCP remains an optional future choice.

Avante loads on command/key use rather than VeryLazy. Its canonical URL is avante-corp/avante.nvim. `Avante acp modes` replaces the deprecated ACPModes shortcut; the alias remains in command triggers for compatibility. Current upstream `make` uses Cargo and writes four native .so libraries under lua; the build completed. History storage is explicitly kept at the original data/avante location, avoiding an implicit move to state/avante and preserving existing conversations. The existing state directory is backed up as well.

Harpoon's five existing shortcuts now trigger loading, with Telescope declared as a real dependency; opening every file no longer initializes its Telescope picker. Lualine uses deferred Noice/Trouble access and a copied theme table. Trouble loads on LspAttach for statusline symbols. LualineMessagePill is defined/restored with Macchiato-compatible colors. The Kulala winbar guard checks both its URI and kulala_ui filetype; it remains until backend-enabled UI acceptance is possible.

## 6. Upgrades and breaking APIs

All 72 installed repositories were considered. 38 moved to reviewed targets; 34 remained current for their chosen track. Stable constraints remain for LuaSnip, ToggleTerm, window-picker, frecency, Mini icons, and CodeCompanion. Telescope's constraint deliberately moves to ^0.2.2. Neo-tree remains on v3.x and Harpoon on harpoon2. Disabled plugins were updated without removing their installed files. Generated doc/tags files were preserved when finishing three upgrades. No Lazy sync/clean was run.

### Treesitter

The current main branch is an incompatible rewrite requiring Neovim 0.12+ and tree-sitter-cli >=0.26.1. This machine runs Neovim 0.12.6; Homebrew tree-sitter-cli 0.27.1 was installed (the existing tree-sitter package was only the C library). The spec is eager as required by upstream. `nvim-treesitter.configs`, ensure_installed=all, and removed module commands are replaced by the new setup/install/update API and a named FileType callback for Neovim highlighting/indentation. The existing module installs `"all"` (follow-up correction: the user asked to restore the old install-everything behavior; an interim 24-language list dropped SQL for Dbee and diff/gitcommit for Neogit). Upstream `"all"` expands to every available parser except tier-4 unsupported ones; there is no ignore option, so the old `ignore_install = { "ipkg" }` has no equivalent and a failing parser only logs an error. The build hook allows 30 minutes and `update()` without arguments refreshes all installed parsers. Because the build hook only runs on plugin install/update, `config` also calls `install_missing_once()`: two seconds after an interactive (non-headless) start it runs `install("all")` asynchronously (already-built parsers are skipped) and, when the task finishes without being interrupted, writes `stdpath("state")/treesitter-install-all.done` so failed parsers are not retried every launch. Delete that file to rerun it. Avante, CodeCompanion, and Kulala result buffers map to Markdown. UFO remains the fold UI/provider owner. Kulala owns its separate kulala_http grammar.

Parser files, Avante history, and Kulala backend state were backed up in `parser-ai-http-state-before.tar.gz` with home-relative archive paths. Plugin-native files were already included in the plugin archive. Parser install/build results and verification are recorded below when complete.

### Telescope and Colorful Winsep

Telescope's old 0.1.x branch would never receive the current APIs. v0.2.2 retains your flex layouts and extensions; extension dependencies now explicitly include frecency and Trouble. Unsupported extensions_list is removed. Colorful Winsep's removed alpha track is replaced with main; no_exec_files becomes excluded_ft, the old symbol array becomes border="bold", animation is explicitly false, and the new two-window indicator is explicitly disabled. This preserves your existing quiet separator behavior.

### Copilot and Kulala

Copilot v3 defaults to a pinned, hash-verified native server download; old apps.json authentication is no longer supported. Suggestion/panel remain disabled in favor of copilot-cmp. Existing auth files are untouched. First-use backend/auth behavior requires a separate check; if needed run :Copilot auth locally. Node 22+ is only required for its optional nodejs backend.

Kulala uses its canonical dont-be-evil-company URL, ^6.33.1, and SessionLoadPost support. Its current backend requires Kulala Core 1.3.1; the installed older binary identifies as 0.7.0 in its version file and cannot be substituted safely. No token was found. The user explicitly chose to upgrade and requested token setup instructions. The plugin update is complete; HTTP execution/formatting acceptance is pending backend download with a valid token. Do not claim the HTTP workflow is already validated.

Official token configuration: open an .http file, enter the token at Kulala's hidden prompt; it is stored in `~/Library/Application Support/kulala-core/license-token` with owner-only permissions and reused across upgrades. Alternatively provide `KULALA_CORE_LICENSE_TOKEN` in the environment of the process launching Neovim. Do not put a real token in this repo, chat, or changelog. The official https://core.kulala.app page manages tokens using an existing API token; public docs did not establish a free/paid price or public signup path. Obtain licensing/access information from the maintainers; do not invent pricing or accept terms on the user's behalf.

Primary references: [Treesitter setup](https://github.com/nvim-treesitter/nvim-treesitter), [Telescope 0.2.2](https://github.com/nvim-telescope/telescope.nvim/releases/tag/v0.2.2), [Colorful Winsep](https://github.com/nvim-zh/colorful-winsep.nvim), [CodeCompanion Codex adapter](https://github.com/olimorris/codecompanion.nvim/blob/v19.27.0/lua/codecompanion/adapters/acp/codex.lua), [Avante](https://github.com/avante-corp/avante.nvim), [Copilot](https://github.com/zbirenbaum/copilot.lua), [Kulala configuration](https://github.com/dont-be-evil-company/kulala.nvim), [Kulala licenses](https://core.kulala.app/).

### Acceptance corrections and new dependency

The first runtime acceptance pass exposed a required upstream dependency absent from the old configuration: Avante's consolidated command now imports `mega.cmdparse`. Added ColinKennedy/mega.cmdparse and its required mega.logging dependency, installed both, and recorded them in the lockfile. They use upstream defaults and have no duplicate custom setup. This is a concrete breaking dependency, not an optional new feature.

Two initial failures came from the test harness rather than the configuration: Neovim `-l` runs before VimEnter/VeryLazy, and macOS resolves /tmp to /private/tmp. Canonical fixture paths fixed the /tmp assertion. Lazy waits for UIEnter in this startup path, so the final startup check uses a real terminal UI rather than trying to prove VeryLazy behavior from a headless harness. A sandbox-only vim.pack directory warning was avoided by running the authorized runtime checks with access to installed plugin paths. Passed cases were not rerun merely for reassurance.

The public HTTP demo uses current `client.assert` instead of undocumented assert helpers. JSONPlaceholder uses parsed `response.body` directly; httpbin retains its genuine response.body.json.data nesting. No public requests were sent.

## 7. Considered changes deliberately not implemented

- **Feature folders, merged plugin files, config→config singular rename, after/lsp layout, a new util folder:** the review proposed these for reducing navigation/boilerplate. The user prefers the existing layout and separate files, so all were declined. Ownership was improved through keys/options inside the existing modules instead.
- **Inlining shared dependency configuration into one consumer:** rejected because future consumers should not depend on that consumer. Existing shared plugins keep their own configuration; every consumer declares its real dependencies. Dependency declarations are not separate installations or repeated setup calls.
- **Deleting unused plugin/dependency declarations or installed directories:** explicitly prohibited. Unused components use cond=false; existing inactive alternatives remain available, and disabled installed repositories received updates.
- **Snacks:** a possible future consolidation of picker/dashboard/terminal/notifier/indent/image/Git helpers, but it changes workflows and requires selecting modules. The agreed baseline preserves current tools; adding overlapping replacements would not repair the identified bugs.
- **Blink:** optional completion migration with distinct source/snippet/Copilot/Avante integration requirements. nvim-cmp remains functional after repairing its graph and snippet behavior; no completion backend replacement was necessary.
- **Ruff:** optional Black/Flake8 replacement with project-rule/output implications. The current formatting/lint policy is preserved until that migration is deliberately chosen.
- **AI frontend consolidation or enabling MCPHub/native MCP tools:** the user has distinct Avante/CodeCompanion/Copilot Chat configuration. No preferred frontend/tool permissions were selected. All frontends remain; unused MCPHub is disabled, not removed.
- **Neogit/LazyGit or Oil/Neo-tree consolidation; replacing UFO with native folds:** these can coexist with distinct workflows. Their presence alone was not evidence that one should be replaced.
- **Updating or replacing the local Barbar development checkout:** the prior implementation scope explicitly preserves this separate repository. It remains at a49658503cceab4c45ac9f37c695de0554df4162. The portable fork fallback is pinned to a49658503cceab4c45ac9f37c695de0554df4162 (origin/configurable-filename-depth, same as the local checkout). Correction: it was first pinned to 539d73d, which is the fork's master and plain upstream (the merge base), so other machines would have lost `filename_depth` and the project-relative label cap. No fast-forward, reset, or local source edits were made.
- **Switching ts_ls to TypeScript 7's tsc server:** project toolchains have not been migrated to TypeScript 7. Keep ts_ls for the current configured toolchain rather than guessing project requirements.
- **Enabling Circom, debugger adapters, Copilot NES, or new mini.ai/mini.surround operations:** these are feature decisions without a demonstrated configured need. Their existing declarations/configurations remain where present.
- **Removing the Kulala/lualine patch:** a real winbar ownership fix. It passes a local guard check; removing it needs backend-enabled UI evidence, which is pending licensing.
- **Automatic format-on-save and automatic Mason package upgrades:** not requested and would alter established editing/project behavior. Plugin updates do not silently change every language tool binary.

The implemented conceptual changes were not limited to tiny edits: Treesitter, Colorful Winsep, AI command dependencies, LSP activation, mapping ownership, and Kulala's backend interface were deliberately migrated. The exclusions above follow the user's constraints or the agreed optional scope, rather than a blanket preference to avoid substantial work.

### Node/Deno regression correction

The selected upstream denols callback searches Deno markers but does not compare Node lockfiles. In a Deno project containing a deeper Node package, ts_ls correctly selects the deeper Node package while denols also selects its parent Deno project. The acceptance fixture reproduced this overlap. The existing denols override now captures the native callback and filters its result when a nearer package-lock.json/yarn.lock/pnpm-lock.yaml/bun.lockb/bun.lock exists. Equal-depth Deno markers still win; standalone Deno/Node and both nesting directions pass. This is a native `(bufnr, on_dir)` wrapper, not the old filename-returning root_pattern function.

### Build and acceptance results

- Lua syntax: all 101 Lua files compile; final syntax/whitespace checks performed after repairs and formatting.
- Existing and newly created Lua files: real LuaLS attachment, completion/snippet capability, and buffer rename shortcut passed. Upstream Deno/TypeScript attachment hooks are preserved. Circom remains disabled.
- Root fixtures: Node-only, Deno-only, Deno within Node, and Node within Deno passed after the narrow guard above.
- AI file references: encoded URI with spaces/#, extreme cursor positions, project-relative links, unsaved buffer reuse, and a split when only a sidebar exists passed. Sidebar contents were retained.
- Treesitter: selected parsers built/updated; Lua, Rust, TS/TSX, Python, TOML, and Markdown queries parse correctly. Dependencies also install ecma/jsx/html_tags. UFO fold actions passed.
- Telescope: fzf-native, frecency, media_files, and ui-select loaded; file picker and Trouble integration passed. Existing fzf-native build remained compatible with unchanged extension revision.
- Completion: cmp/autopairs initialized, LuaSnip jumps forward/back, and InsertLeave preserves snippet state. Remote AI/completion requests were not made; the test prevents Copilot attaching to fixture buffers.
- Avante: Cargo built all four current libraries; native modules require successfully, command registration and explicit approval/history settings passed. CodeCompanion CLI and CopilotChatReset commands register. Copilot Chat's optional tiktoken build was already current.
- Terminals: dynamic size calculations work without an attached UI; a floating terminal opened and closed.
- Terminal UI: actual UIEnter/VeryLazy startup ownership passed; Scope initialized, and unused alternatives remained inactive. Oil/Neo-tree first use passed. Harpoon, Neogit/Telescope integration, and Dbee setup passed.
- Icons and Kulala winbar: real devicons, Barbar commands, and preserving the HTTP result winbar passed. New Kulala HTTP grammar was fetched/built and parsed a local request without invoking its backend/license flow.
- HTTP demo: four post-request scripts pass against mocked responses using Node's VM. No real HTTP requests were issued.
- ImageMagick is installed. Inline image rendering still needs a compatible real user terminal; redirected test output produced a terminal-size warning, not a production configuration repair requirement.

Meaningful checks were run once per group; retries addressed actual dependency/root failures and test-harness assumptions. A duplicated habamax fallback in Lazy's merged options made an overly strict test assertion fail; the final test checks fallback availability, which is the intended behavior. No repeated benchmarking or broad test campaign was performed.

Manual acceptance remaining: authenticate/use the user's AI services (Codex ACP/CLI, Ollama, Copilot/Copilot Chat) with their own credentials; activate Kulala Core with a valid license token and check local HTTP execution/formatting/response tabs; evaluate images in the actual terminal. Credentials were not rotated, tokens were not created, and licensing/purchases were not accepted. Kulala's old binary/history is backed up and retained, but its incompatible old binary is not forced into the new release.

A repository .stylua.toml gives future edits the same tab indentation/double-quote style. Only edited Lua files were formatted. No original Lua file was removed or relocated. Runtime logs were kept outside the repository during testing.

## 8. Installed revision record

The table covers every originally installed repository, plus Avante's two new required dependencies. Full target SHAs are recorded in lazy-lock.json and the saved upgrade-results.json artifact. Local Barbar and its separate portable fallback are described above and are not counted as a managed plugin upgrade.

| Plugin                     | Selected track          | Before   | After    | Result    |
| -------------------------- | ----------------------- | -------- | -------- | --------- |
| Comment.nvim               | master                  | e30b7f20 | e30b7f20 | current   |
| CopilotChat.nvim           | main                    | 2db7b404 | 004ced05 | updated   |
| LuaSnip                    | v2.5.0                  | 642b0c59 | 642b0c59 | current   |
| alpha-nvim                 | main                    | 6c6a89d5 | 4ba26e41 | updated   |
| avante.nvim                | main                    | 98547000 | 4f496566 | updated   |
| catppuccin                 | main                    | 8edd468a | edefef77 | updated   |
| cmp-buffer                 | main                    | b74fab36 | b74fab36 | current   |
| cmp-cmdline                | main                    | d126061b | d126061b | current   |
| cmp-nvim-lsp               | main                    | cbc7b02b | cbc7b02b | current   |
| cmp-nvim-lua               | main                    | e3a22cb0 | e3a22cb0 | current   |
| cmp-path                   | main                    | c6424870 | c6424870 | current   |
| cmp_luasnip                | master                  | 98d9cb5c | 98d9cb5c | current   |
| codecompanion.nvim         | v19.27.0                | 60d03186 | 6794c8bc | updated   |
| colorful-winsep.nvim       | main                    | 7bbe4e13 | 6134b5cd | updated   |
| conform.nvim               | master                  | 619363c3 | 016802de | updated   |
| copilot-cmp                | master                  | 15fc12af | 15fc12af | current   |
| copilot-lsp                | main                    | 1b6d8273 | 1b6d8273 | current   |
| copilot.lua                | master                  | 7b89909d | b4bf055b | updated   |
| diffview.nvim              | main                    | 4516612f | 4516612f | current   |
| focus.nvim                 | master                  | 36ebedee | 36ebedee | current   |
| friendly-snippets          | main                    | 6cd7280a | b4d01b0f | updated   |
| fzf-lua                    | main                    | fea9eedc | 48d7c3db | updated   |
| gitsigns.nvim              | main                    | dd3f588b | 851a051e | updated   |
| harpoon                    | harpoon2                | 87b1a350 | 87b1a350 | current   |
| hererocks                  | master                  | 3db37265 | 5d77b0ba | updated   |
| image.nvim                 | master                  | 44e07129 | 365e2ace | updated   |
| img-clip.nvim              | main                    | b6ddfb97 | 99848daf | updated   |
| indent-blankline.nvim      | master                  | d28a3f70 | f1e186e4 | updated   |
| kulala.nvim                | main                    | b92e6e96 | 1517fd87 | updated   |
| lazy.nvim                  | main                    | 306a0552 | 306a0552 | current   |
| lazydev.nvim               | main                    | ff2cbcba | ff2cbcba | current   |
| lazygit.nvim               | main                    | a04ad0db | 9ffc6103 | updated   |
| lspkind.nvim               | master                  | c7274c48 | c7274c48 | current   |
| luafilesystem              | master                  | a186cca5 | 146ab458 | updated   |
| lualine.nvim               | master                  | 131a558e | 221ce6b2 | updated   |
| mason-lspconfig.nvim       | main                    | 7b01e297 | e17625cd | updated   |
| mason.nvim                 | main                    | bb639d4b | 2a6940af | updated   |
| mcphub.nvim                | main                    | 7cd5db33 | 7cd5db33 | current   |
| mini.icons                 | v0.18.0                 | ff2e4f1d | e56797f9 | updated   |
| mini.pick                  | main                    | 4522d9ab | 8dbbb2c5 | updated   |
| neo-tree.nvim              | v3.x                    | ebd66767 | 1a140830 | updated   |
| neogit                     | master                  | 99326a13 | 70708be9 | updated   |
| noice.nvim                 | main                    | 7bfd9424 | 7bfd9424 | current   |
| nui.nvim                   | main                    | de740991 | 10fc3618 | updated   |
| nvim-autopairs             | master                  | 7b9923ab | 3172f40c | updated   |
| nvim-cmp                   | main                    | a1d50489 | 2ffe79f1 | updated   |
| nvim-dap                   | master                  | 53177153 | cfa2d58f | updated   |
| nvim-dbee                  | master                  | dda51769 | dda51769 | current   |
| nvim-lint                  | master                  | d48f3a76 | f6230a5c | updated   |
| nvim-lspconfig             | master                  | a4ed4e76 | c59fc922 | updated   |
| nvim-notify                | master                  | 8701bece | 8701bece | current   |
| nvim-treesitter            | main                    | cf12346a | 1a4f47b0 | updated   |
| nvim-ufo                   | main                    | ab3eb124 | ab3eb124 | current   |
| nvim-web-devicons          | master                  | 0d7d35fa | 58447c1f | updated   |
| oil.nvim                   | master                  | b91ee5a7 | b73018b7 | updated   |
| plenary.nvim               | master                  | 74b06c6c | 74b06c6c | current   |
| popup.nvim                 | master                  | b7404d35 | b7404d35 | current   |
| promise-async              | main                    | 119e8961 | 119e8961 | current   |
| render-markdown.nvim       | main                    | 5adf0895 | 8e879536 | updated   |
| scope.nvim                 | main                    | 228aabdb | 228aabdb | current   |
| telescope-frecency.nvim    | 1.2.2                   | d4f1bb2a | d4f1bb2a | current   |
| telescope-fzf-native.nvim  | main                    | b25b749b | b25b749b | current   |
| telescope-media-files.nvim | master                  | 0826c7a7 | 0826c7a7 | current   |
| telescope-ui-select.nvim   | master                  | 6e51d7da | 6e51d7da | current   |
| telescope.nvim             | v0.2.2                  | a0bbec21 | 5255aa27 | updated   |
| todo-comments.nvim         | main                    | 31e3c38c | 31e3c38c | current   |
| toggleterm.nvim            | v2.13.1                 | 50ea089f | 50ea089f | current   |
| trouble.nvim               | main                    | bd67efe4 | bd67efe4 | current   |
| ts-comments.nvim           | main                    | 123a9fb1 | a59d6092 | updated   |
| vim-illuminate             | master                  | 0d1e9368 | 1cc33d34 | updated   |
| which-key.nvim             | main                    | 3aab2147 | 3aab2147 | current   |
| window-picker              | v2.4.0                  | 6382540b | 6382540b | current   |
| mega.cmdparse              | required new dependency | new      | 47ea5b1b | installed |
| mega.logging               | required new dependency | new      | 194ad8c3 | installed |

## 8a. Post-review corrections

- **Conform/nvim-lint keys were never wired.** `conform.keys` and `nvim_lint.keys` existed but `plugins/diagnostics/init.lua` did not pass them to the specs. Conform had no other trigger (no event/cmd, `defaults.lazy = true`), so it never loaded and `<leader>fm` was unmapped; `<leader>ll` was unmapped too. Both specs now set `keys = ...`; Conform also gets `cmd = { "ConformInfo" }`. Verified: `<leader>fm` loads Conform and lists stylua for Lua.
- **Runtime Neovim version.** The earlier acceptance ran `/opt/homebrew/bin/nvim` (0.12.6), but the user's PATH puts bob's `~/.local/share/bob/nvim-bin` first, and bob was on 0.11.7. Under 0.11.7, Avante aborts startup ("Avante requires at least nvim-0.12") and Treesitter `main` is unsupported. bob 4.2.0 defaults to `~/Library/Application Support/bob` on macOS, while the user's PATH and `~/.local/share/bob/env/env.sh` use `~/.local/share/bob`. `~/Library/Application Support/bob/config.json` now sets `downloads_location`/`installation_location` to the `~/.local/share/bob` paths, and `bob use 0.12.6` (latest stable) was run. 0.11.7 remains installed for rollback. Homebrew's neovim 0.12.6 is still installed but shadowed on PATH.
- **Treesitter parsers.** `M.parsers = "all"` was already restored, but only 24 parsers had been built and the background `install_missing_once()` only runs in an interactive UI. `install("all")` was run headlessly to build all of them: 297/297 languages installed with Neovim 0.12.6 and tree-sitter-cli 0.27.1. The `treesitter-install-all.done` stamp was written so the interactive background pass does not rerun.

- **Kulala activation and HTTP formatting.** The user entered the license token through Kulala's prompt: `~/Library/Application Support/kulala-core/license-token` exists with 0600 permissions, and `stdpath("data")/kulala.nvim/bin/kulala-core` is 1.3.1 (`version.txt`), matching `Globals.BACKEND_VERSION`. A request against a local `python3 -m http.server` returned 200 and rendered in the `kulala_ui` buffer. However, `kulala-core-lsp` does not advertise `textDocument/formatting`, so the earlier `http = { lsp_format = "prefer" }` did nothing (`[LSP] Format request failed, no matching language servers`). Kulala's README still points to the separate kulala-fmt. `http` now uses Conform's built-in `kulala-fmt` (same command/args as the original custom formatter), and `kulala-fmt` is back in `mason/settings.lua` `ensure_installed`. Verified: `<leader>fm` normalizes a messy request (separator spacing, header casing, JSON body).

- **Icon provider reverted to mini.icons.** The migration disabled mini.icons and made real nvim-web-devicons the provider, claiming the Barbar fork needs the "full API". Barbar only calls `get_icon(name, ext, { default = true })`; across lualine, neo-tree, telescope, alpha, avante, oil and trouble only `get_icon`, `get_icon_by_filetype`, `setup` and `has_loaded` are used, all covered by `MiniIcons.mock_nvim_web_devicons()`. The user reported misplaced/overlapping tab icons on both 0.11.7 and 0.12.6 (so not the Neovim update). Barbar's computed layout widths were identical across versions. mini.icons is enabled again (`cond = false` removed); `mini-icons.lua` gains an `init` that sets `package.preload["nvim-web-devicons"]` to install the mock on first require, so the mock wins regardless of load order. The `nvim-web-devicons` dependency Codex added to Barbar was removed (not in the original spec); alpha's and other consumers' declarations are unchanged. The user still needs to confirm the visual result in iTerm2 (FiraCode Nerd Font, non-Mono).
- **Comment.nvim re-enabled.** It was active before the migration (default `setup()`), so disabling it removed `gb`/`gbc`/`gco`/`gcO`/`gcA`, which native `gc` lacks. Restored as before: Comment.nvim plus ts-comments.
- **Deleted comments restored.** The migration removed ~200 comment lines, including commented-out code the user kept. Restored: section headers for mappings still in `configs/mappings.lua` and the commented `<C-b>`/`<C-e>`/`nomap` lines; Barbar's commented `BufferGoto 2-9` lines and command notes beside `barbar.lua` `M.keys`; the commented Bufferline test mappings at the end of `bufferline/bufferline.lua`; the commented old nvim-cmp config after `return M` in `nvim-cmp.lua` (verbatim); the commented `M.handlers` block in `lspconfig/init.lua`; the lualine `hl_group` notes. Comments describing code that was replaced (old winsep options, the old mason-lspconfig loop, leader setup moved to options.lua) were not restored. The terminal escape description is back to its original text.
- **Barbar fork synced (separate repo, user-requested).** `~/projects/lua/barbar.nvim`: added an `upstream` remote (romgrk/barbar.nvim), fast-forwarded local `master` to upstream 337ecfa (tracking origin/master), and merged upstream into `configurable-filename-depth` with a merge commit (3aa77e1, no conflicts; no rebase, so PR #661's history is intact). Nothing pushed. The config's fallback `commit` still pins a496585 (the pushed branch head); update it to the merge commit only after pushing.

- **Catppuccin integrations pinned to the pre-update set.** catppuccin 8edd468a → edefef77 includes 058e83d `fix!: remove default_integrations`, which also makes `auto_integrations = true` the default. Detection (lazy plugin names → integration mappings) enabled the barbar integration, which sets `Buffer{Current,Visible,Inactive}Sign` to `fg = blue` on the tab background. That suits Barbar's default `▎` sign but breaks the `slanted` preset, whose U+E0BC/U+E0BE separators need `fg = fill bg` and `bg = tab bg` (Barbar's own BufferDefault*Sign groups). Previously barbar was not in catppuccin's default set, so Barbar computed its own colours. The colorscheme spec now passes `opts` with `auto_integrations = false` and the exact old default `integrations` table copied from 8edd468a, then calls `setup(opts)` before `colorscheme catppuccin-macchiato`. Verified: barbar integration nil; BufferCurrentSign fg #1e2030 on bg #24273a; colorful_winsep integration disabled. When nvim-cmp → blink.cmp happens, `blink_cmp` is already in this list.

## 8b. nvim-cmp → blink.cmp migration

Inventory: every installed plugin was scanned for `require("cmp")`, `cmp_nvim_lsp`, nvim-cmp references and blink integrations. Consumers and what each now uses:

| Consumer                                                                          | Before                                                                                                                                           | Now                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Completion engine (`plugins/nvim-cmp`)                                            | nvim-cmp, InsertEnter                                                                                                                            | `plugins/blink-cmp/` (new folder, same init.lua + module pattern): `saghen/blink.cmp` `version = "1.*"` (release tags give prebuilt fuzzy binaries; 1.10.2 / 78336bc), InsertEnter, deps LuaSnip, lspkind, blink.compat. nvim-cmp spec `cond = false`, opts kept.                                                                                                                                                                                                                                                                                                                                   |
| cmp sources                                                                       | cmp_luasnip, cmp-nvim-lsp, cmp-buffer, cmp-path (+ already-disabled cmp-nvim-lua/cmp-cmdline)                                                    | `cond = false` on each dependency entry. blink built-ins lsp/buffer/path, `snippets.preset = "luasnip"`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| Copilot                                                                           | copilot-cmp                                                                                                                                      | copilot-cmp `cond = false`; new `fang2hou/blink-copilot` spec in `plugins/copilot/` (`blink-copilot.lua` module, depends on copilot.lua, lazy). Not a blink dependency on purpose: blink loads at the first LSP capabilities request (BufReadPre), and making blink-copilot a dependency would start Copilot then instead of InsertEnter. blink's `module = "blink-copilot"` triggers Lazy's module autoload on first use. `async = true`, no score_offset (copilot-cmp had no priority either).                                                                                                    |
| lazydev                                                                           | `{ name = "lazydev", group_index = 0 }`                                                                                                          | `per_filetype.lua = { inherit_defaults = true, "lazydev" }`, provider `lazydev.integrations.blink`, `score_offset = 100` (lazydev README). lazydev's own cmp auto-registration with the blink.compat shim is harmless.                                                                                                                                                                                                                                                                                                                                                                              |
| LSP capabilities (`lspconfig/init.lua`, `diagnostics/init.lua`)                   | `require("cmp_nvim_lsp").default_capabilities()`, dep cmp-nvim-lsp                                                                               | `require("blink.cmp").get_lsp_capabilities()` (+ existing utf-16 positionEncodings), dep `saghen/blink.cmp`, cmp-nvim-lsp `cond = false`. Explicit rather than relying on blink's plugin-file `vim.lsp.config("*")` merge, since servers start before InsertEnter. Verified snippetSupport/labelDetailsSupport on lua_ls and typos_lsp.                                                                                                                                                                                                                                                             |
| nvim-autopairs                                                                    | dep nvim-cmp + `cmp.event:on("confirm_done", …)`                                                                                                 | dep `{ "hrsh7th/nvim-cmp", cond = false }`; hook kept but guarded by `lazy.core.config.plugins["nvim-cmp"]._.loaded`. A `pcall(require, "cmp")` guard would be wrong: blink.compat ships a `cmp` shim (with `cmp.event`). Brackets on accept: blink `completion.accept.auto_brackets`.                                                                                                                                                                                                                                                                                                              |
| lspkind                                                                           | cmp formatter                                                                                                                                    | Still enabled; `kind_icon` component uses `lspkind.symbol_map[ctx.kind]` (Copilot `` via `lspkind.init`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| Avante                                                                            | dep nvim-cmp; `avante/init.lua` registers avante_commands/mentions/prompt_mentions/shortcuts via `require("cmp")` and calls `cmp.setup.filetype` | deps `{ "hrsh7th/nvim-cmp", cond = false }`, blink.cmp, `saghen/blink.compat` (2.*; its `cmp.setup.filetype` is a no-op). Providers `module = "blink.compat.source"` with avante README's score offsets; `per_filetype.AvanteInput = { avante_commands, avante_mentions, avante_shortcuts }`, `AvantePromptInput = { avante_prompt_mentions }`, matching Avante's old `cmp.setup.filetype` (its `avante_files` entry is never registered by current Avante, so omitted). Verified all four registered. Kaiser-Yang/blink-cmp-avante was not used (separate reimplementation, last updated 2025-07). |
| CodeCompanion                                                                     | auto-detects; cmp provider when cmp present and blink absent                                                                                     | Auto-selects `blink` (verified) and self-registers its provider and codecompanion filetype sources. No config change.                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| Noice                                                                             | `lsp.override["cmp.entry.get_documentation"] = true`                                                                                             | `false` with note (override is attached only if `cmp.entry` loads; blink highlights docs with Treesitter).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| Highlights (`configs/autocmds.lua`)                                               | CmpItemKindCopilot                                                                                                                               | Kept, plus BlinkCmpKindCopilot (same `#6CC644`). Catppuccin already pins `cmp` and `blink_cmp = { style = "bordered" }` integrations.                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| CopilotChat, Kulala, render-markdown, Dbee, fzf-lua (disabled), mcphub (disabled) | —                                                                                                                                                | No change: CopilotChat uses its own omnifunc; Kulala completes through its LSP (and has a blink workaround); render-markdown completions were and stay off; Dbee has no completion integration.                                                                                                                                                                                                                                                                                                                                                                                                     |

Behavior mapping: keymap `preset = "none"` with the old keys only. `<Tab>`: `select_and_accept` when the menu is visible, else `luasnip.expand_or_locally_jumpable()` → `expand_or_jump` (scheduled, since blink keymaps are `expr`), then `snippet_forward`, then fallback. `snippet_forward`/`snippet_backward` are listed because blink only installs select-mode mappings for keys that contain a snippet command; without them Tab/S-Tab would not jump from a selected LuaSnip placeholder (verified: expand → `<Tab>` selects 2nd placeholder → `<S-Tab>` back to 1st, mode `s`). Sorting: `{ "exact", "score", cmp_kind, "sort_text", cmp_length }` where `cmp_kind`/`cmp_length` reproduce nvim-cmp's comparators (Snippet first, Text last); recently_used/locality map to blink's frecency/proximity inside `score`; offset/order have no blink equivalent. Selection: preselect + auto_insert (nvim-cmp `select_next_item` default Insert behaviour, `completeopt = menu,menuone`). `lsp.fallbacks = {}` keeps buffer items alongside LSP as in nvim-cmp's single group. Menu: rounded border, old Pmenu winhighlight, no scrollbar, padding 0, label max 50, source-icon column (unmapped sources show their name, as before). Docs: auto-show with 0 ms delay, old (undefined) CmpDoc winhighlight kept for identical look. `cmdline.enabled = false`, `signature.enabled = false`, ghost text on.

## 8c. Copilot NES, CopilotChat removal, enabled-for-later plugins

- **NES.** `copilotlsp-nvim/copilot-lsp` enabled as copilot.lua's dependency with `init = copilot_lsp.init` (sets `vim.g.copilot_nes_debounce = 500`, moved from the top of `copilot.lua`; copilot.lua's README says copilot-lsp settings belong in its `init`). copilot.lua `nes = { enabled = true, keymap = { accept_and_goto = "<Tab>", accept = false, dismiss = "<Esc>" } }`; `auto_trigger` left at its default (copilot-lsp requests on debounced TextChanged/TextChangedI regardless, and copilot.lua's `nes_set_auto_trigger` path looks broken upstream). copilot.lua registers these buffer-local Normal-mode maps with passthrough: it saves the existing map (your global `<Esc>` → `:noh` callback) and calls it when there is no suggestion; `<Tab>` with no previous map returns itself (native `<Tab>`/`<C-i>`). Verified: nes initialized with the `copilot` client attached, both maps present, `<Esc>` still clears `v:hlsearch`. Whether suggestions actually appear depends on the user's Copilot plan. copilot.lua v3 already runs GitHub's official Copilot language server binary (`server.type = "binary"`), so copilot.vim or a bare `copilot_ls` setup was not adopted; folke/sidekick.nvim is an active NES alternative but would mean a separate Copilot LSP setup.
- **CopilotChat removed (user request).** Spec deleted from `plugins/copilot/init.lua`, `copilot-chat.lua` deleted, installed `CopilotChat.nvim` (with its tiktoken build) deleted, lockfile entry removed. Earlier notes mentioning CopilotChat (CopilotChatReset lazy command, tiktoken) are historical.
- **popup.nvim deleted (user request).** No installed plugin requires `popup`; Telescope 0.2 does not use it. Dependency line, installed directory and lockfile entry removed.
- **Bufferline removed (user request).** `plugins/bufferline/` deleted (spec, opts, and the commented Bufferline test mappings restored in 8a). It was never installed and had no lockfile entry.
- **Enabled for later configuration (user request):** fzf-lua (Neogit optional dep; Neogit keeps `integrations.fzf_lua = false`; CodeCompanion's picker detection tries Telescope first and Avante pins Telescope, so no picker changes), nvim-dap (Telescope dep), mcphub (CodeCompanion dep; its plugin file only defines `:MCPHub` and highlights unless `vim.g.mcphub` is set; the `mcp-hub` binary is not installed). Each has a `TODO:` comment for todo-comments. mini.pick stays disabled (not requested).
- **luafilesystem removed (user request).** `plugins/luafilesystem/` deleted, plus `lazy/luafilesystem`, `lazy-rocks/luafilesystem` and its lockfile entry. No code required `lfs` (conform already used `nvim_get_runtime_file`). Startup verified clean.
- **mini.pick removed (user request).** It was one of Neogit README's "only one of these is needed" pickers; dependency line, installed directory and lockfile entry removed. Neogit's `integrations.mini_pick = false` is kept (it only disables the integration).
- Still disabled: the nvim-cmp family (kept until the user is comfortable with blink), winshift (kept by request; never installed).

- **copilot-lsp removed afterwards (user request).** Last code commit 2025-12-30, 17 open issues, NES marked experimental by both copilot-lsp and copilot.lua. Dependency and `copilot-lsp.lua` deleted, installed directory and lockfile entry removed; the `nes` block in `copilot.lua` is back to the user's original commented form, and the debounce global is commented out. Future NES option: folke/sidekick.nvim, which needs Copilot as a native `vim.lsp.enable("copilot")` server (Mason `copilot-language-server`, `:LspCopilotSignIn`) and therefore replacing copilot.lua; blink-copilot supports that server.

## 8d. Version policy (user request)

Policy: `defaults.version = false` in `configs/lazy.lua` (follow the default branch head). Plugins that actively publish releases set `version = "*"`, which has no major-version ceiling. lazy.nvim's `get_target` applies `defaults.version` only when a spec has neither `version` nor `branch`, and falls back to the branch head when no semver tag exists.

Classification was measured from the installed repositories (latest semver tag via `lazy.manage.git.get_versions`, commits from that tag to `origin/HEAD`, tag date). "Actively releasing" = newest release within about 12 months **and** within about 30 commits of the default branch. Stale-release projects follow main, because applying `"*"` to them would have downgraded working code by up to 889 commits (fzf-lua 0.7), 498 (nvim-treesitter v0.10.0, pre-rewrite master API), 233 (neogit v3.0.0) or 123 (nvim-web-devicons v0.100), and their post-release commits include Neovim 0.11/0.12 fixes.

- `version = "*"`: LuaSnip, blink.cmp (240 commits after v1.10.2, but releases are required for prebuilt fuzzy binaries), catppuccin (v2.0.0 predates 058e83d; the pinned `auto_integrations = false` + explicit list works on both, verified Barbar sign highlights), codecompanion, copilot.lua, image.nvim, indent-blankline, kulala, mason, mason-lspconfig, mini.icons, neo-tree (was `branch = "v3.x"`), nvim-lspconfig, oil, render-markdown, telescope (29 after v0.2.2), todo-comments, window-picker.
- Moved from `"*"` to `version = false` with a dated comment: toggleterm (v2.13.1, Dec 2024), telescope-frecency (1.2.2, Sep 2025; converted `file_frecency.bin` to `file_frecency_v2.bin`, v1 kept), blink.compat (v2.5.0, Mar 2025).
- Branches kept: nvim-treesitter `main` (required), harpoon `harpoon2`, colorful-winsep `main` (no tags). Avante `version = false` (upstream: never `"*"`). Barbar: local dir; the fallback `commit` pin is unchanged.
- Everything else (including dependency-only plugins such as plenary, nui, promise-async, mega.*, hererocks) inherits the default and follows its branch. lazy.nvim itself is unchanged.
- Applied with a full `require("lazy").update()`: 11 lockfile changes (blink.compat, catppuccin, image.nvim, lazydev, mason-lspconfig, neo-tree, nvim-lspconfig, oil, render-markdown, telescope-frecency, toggleterm), no errors. Re-verified: Treesitter + LSP on Lua/TS/Python/Markdown, Barbar slanted sign highlights, kulala-fmt formatting, a local Kulala request (200), blink sources (lsp/buffer/copilot) and all completion keys including select-mode snippet jumps.
- An earlier targeted `lazy.update({ plugins = ... })` silently applied nothing because one name was wrong (`nvim-window-picker`; the plugin name is `window-picker`).

## 8e. Shortcut conflict fixes (user-approved)

- Avante: `<leader>ian` = new ask (function `require("avante.api").ask({ new_chat = true })`, n+x, also loads Avante), `<leader>iaN` = `AvanteChatNew`, zen mode `mappings.zen_mode = "<leader>iaz"` (default `<leader>az` made `<leader>a`, Harpoon add, wait `timeoutlen`). `behaviour.auto_set_keymaps = false`, because Avante's `safe_keymap_set` only skips a key when a lazy key handler has the same lhs in the same mode, and its ask/new_ask/zen/edit use mode `"v"` (x+s). The four keys it added that the config lacked are now lazy keys with `remap = true` to Avante's `<Plug>` maps: iad (ToggleDebug), iaC (ToggleSelection), iaS (ToggleSuggestion), iaB (AddAllBuffers).
- LSP: user maps `gi`, `gr`, `<leader>rn`, `<leader>ca`, `<leader>D` commented out in favour of Neovim 0.11+ defaults `gri`, `grr`, `grn`, `gra`, `grt`. This removes the `gr` prefix wait and restores built-in `gi`. `gd`, `gD`, `gh`, `<leader>sh`, workspace maps kept.
- Select-mode leakage: every user/plugin mapping that used `"v"` now uses `"x"`: `mappings.lua` window keys and `<`/`>`; the duplicate `"v"` `<A-j>/<A-k>` are commented out (the `"x"` versions already existed); gitsigns `<leader>hs/hr`; CodeCompanion; Avante `iaa`/`iae`. Kulala's defaults "Send request", "Send request <cr>" (ft http/rest) and "Send all requests" use `{ "n", "v" }`; `global_keymaps` is now a table overriding just those three by name with `{ "n", "x" }` (Kulala applies `global_keymaps_prefix` only to its defaults, so the overrides carry full lhs). Verified: the only remaining select-mode maps are Neovim's own `<Tab>`/`<S-Tab>` (vim.snippet) and `<C-S>` (plus blink's buffer-local snippet keys on InsertEnter).
- Insert `<C-h/j/k/l>`, Visual `J`/`K` and Visual `p` (`"_dP`) commented out at the user's request (built-ins restored; Visual `P` replaces the `p` trick).

- Code lens: `M.on_attach` (lspconfig/init.lua) now receives the client and, when it supports `textDocument/codeLens`, calls `vim.lsp.codelens.enable(true, { bufnr })` (Neovim 0.12 API) and maps buffer-local `<leader>lc` to toggle via `is_enabled({ bufnr = 0 })`. Verified with rust-analyzer on a cargo test crate: 5 lenses (Run Tests/Debug, Run Test/Debug, one lazily resolved), toggle off/on works.
- Barbar pin `<A-p>` → `<leader>bp`. vim-illuminate only creates `<a-n>`/`<a-p>` in its plugin file when `has_keymap` is false, so `<A-n>`/`<A-p>` are now explicit lazy keys in `illuminate/vim-illuminate.lua` (`M.keys`, wired in its spec).
- Harpoon: `<leader>a` → `<leader>ja`, `<leader>hi` → `<leader>jj` in both the config maps and the lazy key stubs; no other `<leader>j` keys exist. `<leader>1`–`4` jumps intentionally not added (user will add if needed).

## 8f. Plugin review follow-ups

- telescope-frecency mapped at `<leader>fr` (`Telescope frecency`); it was loaded via `load_extension` but had no key.
- gitsigns lazy keys renamed `<leader>h{s,r,S,u,R,p,b,d,D}` → `<leader>g…` (11 entries incl. the two Visual `x` ones). Only other `<leader>g` key: `<leader>gt` (Telescope git_status).
- image.nvim (`plugins/image/init.lua`): `cond` from terminal detection (`KITTY_WINDOW_ID`, `TERM` xterm-kitty/xterm-ghostty, `TERM_PROGRAM` ghostty/WezTerm → `kitty`; `TERM_PROGRAM == "iTerm.app"` or `WT_SESSION` → `sixel`; otherwise disabled). `processor = "magick_cli"` (README default in this version; needs the `magick` CLI, present via Homebrew). Verified: neo-tree loads with image.nvim enabled and disabled; headless runs no longer emit image.nvim terminal-size noise when TERM_PROGRAM is unset. Inside tmux TERM_PROGRAM becomes `tmux`, so image.nvim stays off there until tmux passthrough is configured. Visual rendering in iTerm2 with Sixel is unverified (user to check).
- nvim-surround added (`plugins/nvim-surround/`, `version = "*"` → v4.0.5, VeryLazy, default keymaps). Verified ysiw", cs"', ds'.
- Decisions recorded: keep focus.nvim (user enables it per project), scope.nvim, Comment.nvim (better per-language results than built-in gc), both Neogit and LazyGit, both Avante and CodeCompanion, Dbee.

## 8g. Neo-tree proportional layout

`plugins/neo-tree/keep-layout.lua`, wired through neo-tree `event_handlers` (`neo_tree_window_before_open`, `after_open`, `before_close`, `after_close`) plus a `WinClosed` autocmd for closing the tree with `:q`, which skips neo-tree's close events. Sidebar positions only (left/right); float/current are ignored. `equalalways` stays false (true would equalize every window).

- before_open: store widths of scalable windows (non-float, not neo-tree, not `winfixwidth`) and the free width = `columns` minus top-level-row fixed leaves (tree / winfixwidth) incl. separators.
- after_open: `vim.schedule` (after neo-tree sizes its own window), scale stored widths by `free_now / free`, apply left-to-right by window column in two passes (Vim gives each difference to the next window), store the resulting widths.
- before_close / WinClosed: capture widths while the tree is still in the layout. Measuring after close is wrong because Vim has already given the tree's columns to a neighbour; that produced 92/8/98 instead of 40/60/98 in testing.
- restore (after_close / scheduled WinClosed): if the captured widths equal the post-open widths, apply the original widths exactly; otherwise scale the captured widths by `free_now / free_closing`.
- Verified headless at 200 columns: 50/50, 70/30, three columns, stacked left + right, a fixed 30-column right panel, resizing while open, and `:q`. All restore exactly except "resize while open", which keeps the new ratio. Open widths can differ by one column from the exact ratio because of rounding and separators.

## 8h. `nvim .` stray empty buffer

Reproduced in a real pseudo-terminal (VeryLazy needs a UI; the sandbox blocks `--listen` sockets, so the probe script ran inside Neovim and wrote its state to a file). With netrw disabled and neo-tree on VeryLazy, the folder buffer stayed until the user opened a file from the tree. neo-tree's `setup/netrw.lua` hijack is debounced: it fired from the BufEnter of the folder buffer when the tree moved into the main window to open the file, and its callback then replaced `dir_window`'s buffer with a new `nvim_create_buf(true, false)` without checking that the window already showed the file. Traced `BufNew` tracebacks to `netrw.lua:67`.

Fix: (1) neo-tree spec `init` requires `neo-tree` when `argc(-1) == 1` and `argv(0)` is a directory, so lazy.nvim loads it during startup and the hijack (open_default) runs before any interaction (the tree now opens automatically for `nvim <folder>`). (2) `configs/autocmds.lua` BufEnter (named, normal buffers) schedules deletion of listed buffers that are unnamed, `buftype == ""`, unmodified, a single empty line and in no window (the hijack placeholder Vim does not reuse). Verified: `nvim .` → Enter on a file leaves only that file listed and focused; `nvim file` and `nvim` unaffected.

Correction: an earlier note claimed plain `nvim` shows no Alpha dashboard. That was a test artifact: alpha's `should_skip_alpha()` skips when `v:argv` contains `-c`, which the probe used. A probe without `-c` (reading the rendered screen) shows the dashboard.

## 8i. Go-to-definition regression (lazydev) and `<C-]>` timeout

- Symptom: in `~/.config/nvim/lua/**`, `gd`/`<C-]>` on fields of the user's own modules (`toggleterm.keys`) found nothing; plugin modules (`require("lazy")`) and locals worked. lua_ls was attached (root `~/.config/nvim`).
- Cause: 8d moved lazydev from main (ff2cbcb) to `version = "*"` (v1.10.0 / 01bc2aa). In its `lua_root` mode lazydev sends `runtime.pathStrict = true`, `runtime.path = {"?.lua","?/init.lua"}`, `workspace.ignoreDir = {"/lua"}` and the config `lua/` as a library; with v1.10.0 own-module definitions return nothing. Isolated by forcing `require("lazydev.config").lua_root = false` (fixed) and by checking out origin/main temporarily (fixed with `lua_root` on). Resolution: lazydev back to `version = false` (main, ff2cbcb, as before 8d). The 8d rule ("release < 12 months and <= 30 commits behind") missed this; releases can lag real fixes.
- `<C-]>`: Neovim 0.12's `vim.lsp.tagfunc` calls `buf_request_sync(..., 'textDocument/definition', ...)` with the default 1000 ms timeout; the first library lookup in a session took ~1070 ms, so the tagfunc returned NIL and Vim fell back to tags files (E433). A buffer-local `<C-]>` → `vim.lsp.buf.definition` mapping was tried and verified (async, pushes the tagstack), then reverted at the user's request; it stays commented out in `M.on_attach`. Built-in `<C-]>` can still hit the 1 s limit on the first lookup of a session.

## 8j. Version policy replaced: follow each plugin's docs

8d's "release < 12 months and close to main" rule caused real downgrades (installed commits vs the pre-8d lockfile): neo-tree -44 (branch v3.x → tag), image.nvim -22, nvim-lspconfig -20, mason-lspconfig -20, catppuccin -16, oil -8, render-markdown -2, lazydev -7 (see 8i). It also left blink.cmp on `"*"`, whose README warns v2 is breaking (stay on `version = "1.*"` / `branch = 'v1'`), so v2 would have been installed on release.

Method: (A) version fields of every spec in the pre-Codex backup, (B) each repo's current GitHub README (install snippets), (C) current specs; plus installed commits (pre-Codex `installed-plugins.json`, pre-8d lockfile, current). Policy: docs recommendation > user's original setting > default branch (`defaults.version = false`).

- Docs/original restored: neo-tree `branch = "v3.x"`, LuaSnip `"v2.*"`, window-picker `"2.*"`, toggleterm `"*"`, telescope-frecency `"*"` (user's comment restored; the pre-migration `file_frecency.bin` is still read by the release), CodeCompanion `"^19.0.0"` (user's original; README gives none).
- Docs: blink.cmp `"1.*"`, blink.compat `"2.*"`, nvim-surround `"^4.0.0"`. mega.cmdparse/mega.logging README suggests `"v1.*"`, but they are Avante dependencies and stay on their default branch like Avante.
- Default branch (no docs version, none originally): catppuccin, image.nvim, nvim-lspconfig, mason, mason-lspconfig, oil, render-markdown, copilot.lua, kulala, indent-blankline, todo-comments.
- Kept: telescope `"*"` (README `version = '*'`; the original `branch = "0.1.x"` is a legacy branch), mini.icons `"*"` (README stable option), Avante `version = false` (README), harpoon `harpoon2`, treesitter `main`, colorful-winsep `main` (default branch).
- Note: image.nvim is `cond`-gated on the terminal, so `lazy.update()` from a headless run without `TERM_PROGRAM` skips it; it was updated with `TERM_PROGRAM=iTerm.app`.
- Verified after the full update: no installed plugin is behind the pre-8d lockfile; files/LSP/Treesitter, blink (sources, keys, snippet select-mode jumps, Avante compat sources, CodeCompanion provider), kulala-fmt, a local Kulala request, the neo-tree layout scenarios, the Barbar sign highlights, and own-module `gd` all pass.

- Stale-release override (user's heuristic): for every plugin pinned to a release or release branch, compared release date, commits on the default branch since that release, the last default-branch commit, and the release cadence. Moved to `version = false`: telescope.nvim (v0.2.2 2026-02-16; +29 on master through 2026-08-17 incl. `fix: vim.deprecation of vim.F`; master requires Nvim 0.11+) and telescope-frecency (1.2.2 2025-09-24; +6 incl. `fix: add shim for deprecated vim.F.npcall`, v2 database). Kept on releases: LuaSnip (releases every 4-6 months), neo-tree v3.x (releases every 1-3 months), CodeCompanion, nvim-surround, mini.icons (recent releases), toggleterm/blink.compat/window-picker (default branch also inactive), blink.cmp `1.*` (origin/v1 has nothing after v1.10.2; main is v2). Verified find_files, live_grep, frecency, the lazygit extension and ui-select; `checkhealth vim.deprecated` reports nothing for Telescope.

## 8k. Queued plugin changes

- **Alpha:** `startup/alpha.lua` sets `dashboard.section.buttons.val` to single-letter buttons for real commands (Telescope find_files/frecency/oldfiles/live_grep, AutoSession restore, Neotree focus, Neogit, LazyGit, Telescope find_files in stdpath("config"), Lazy, Mason, checkhealth, qa) and a footer with Neovim version + plugin count. Verified in a pseudo-terminal: the buttons render and `f` opens Telescope.
- **Big file:** `configs/autocmds.lua` adds `vim.filetype.add({ pattern = { [".*"] = { fn, { priority = math.huge } } } })`, returning `bigfile` when size > 1.5 MB or (size - lines) / lines > 1000 (the function returns nil once the filetype is already `bigfile`, so `vim.filetype.match({ buf })` inside the FileType handler still finds the real type). The FileType `bigfile` handler notifies, sets manual folds and conceallevel 0, detaches UFO (`provider_selector` also returns `""` for bigfile), disables ibl via `setup_buffer`, pauses illuminate, and sets `syntax` to the real filetype. An LspAttach handler detaches any client from bigfile buffers (typos_lsp attaches to every filetype). Verified: 2.4 MB JSON and 600 KB minified JSON → bigfile, no Treesitter/LSP; small JSON unchanged.
- **nvim-treesitter-textobjects** (`plugins/nvim-treesitter-textobjects/`, `branch = "main"` per README, lazy via keys, `select.lookahead`, linewise function/class, `move.set_jumps`): `af/if ac/ic aa/ia al/il` (x, o), `]f [f ]F [F` (n, x, o). It avoids `]]`/`[[`/`]m`, so `vim.g.no_plugin_maps` is not needed. Verified dif/daf/cia/]f/[f.
- **grug-far** (`plugins/grug-far/`, default branch; no releases): `<leader>fs` (n: prefill `<cword>`; x: `with_visual_selection`), `<leader>fS` (prefill `paths = expand("%")`), `cmd` GrugFar/GrugFarWithin; in-panel keys use `<localleader>` (`\`). Verified an end-to-end two-file rename via `inst:replace()`.
- **nvim-treesitter-context** (`plugins/nvim-treesitter-context/`, default branch; only release v1.0.0 2025-05, main active): `max_lines = 3`, `trim_scope = "outer"`; `<leader>tc` sets `require("treesitter-context.config").max_lines` through `vim.ui.input` (read on every update in `context.calc_max_lines`), then fires CursorMoved. No enable/disable key, as requested. Context is capped by the rows between the window top and the cursor (mode = cursor). Verified 3 → 1 lines.
- **auto-session** (`plugins/auto-session/`, `lazy = false` per README, default branch): `sessionoptions = "buffers,curdir,help,tabpages,winsize,winpos,localoptions"` (README recommendation minus blank/terminal/folds), `suppressed_dirs = { "~/", "~/Downloads", "/" }`, `bypass_save_filetypes = { "alpha" }`, `close_unsupported_windows = true`, `continue_restore_on_error = true`. Verified in a pty: `nvim .` → open 2 files + tree + terminal → quit → `nvim .` restores both files (tree re-opens through the neo-tree hijack, terminal not restored, no errors, no stray buffer) → plain `nvim` restores. The test session file was deleted.
- **Dbee → vim-dadbod-ui** (`plugins/vim-dadbod-ui/`; deps vim-dadbod and vim-dadbod-completion per README): `db_ui_save_location = stdpath("data") .. "/db_ui"`, `<leader>db` → DBUIToggle. nvim-dbee `cond = false`. Migrated the 2 connections from `~/.local/state/nvim/dbee/persistence.json` into `db_ui/connections.json` (file-to-file, mode 0600, URLs never printed) and copied `notes/<id>/ex.sql` to `db_ui/stack-overflow-db/ex.sql` (originals untouched). blink: `per_filetype.sql/mysql/plsql = { "snippets", "dadbod", "buffer" }`, provider `dadbod = { module = "vim_dadbod_completion.blink" }`. lualine winbar disabled for `dbui`/`dbout`. Verified: the drawer lists both connections and "Saved queries (1)"; the connection showed ✕ because the database server was not running.
- telescope-media-files removed (dependency, `load_extension`, installed directory, lockfile entry). `picture.png` (480×270, ImageMagick) added to the config root for image testing (not gitignored; delete after testing).

## 8l. auto-session restore error loop

- Symptom: `Error restoring session, disabling auto save.` on every start in `~/.config/nvim`; `picture.png` reopened after it was deleted.
- Cause: `sessionoptions` contained `localoptions`, so the session stored `setlocal filetype=image_nvim`, `nomodifiable`, `buftype=nowrite` and rendered lualine `statusline`/`winbar` strings (one embedded an image.nvim traceback with a literal tab). `default_restore_error_handler` returns false on any non-fold/help error, which disables auto-save, so the bad session file was never overwritten.
- Fix: `localoptions` removed from `sessionoptions` (`auto-session/auto-session.lua` `M.init`); stale `~/.local/share/nvim/sessions/%2FUsers%2F...%2Fnvim.vim` deleted.
- Test (pty): session saved with `a.lua` + `pic.png` split, image deleted, restart → no restore error, `a.lua` restored, session re-saved on quit.

## 8m. Review fixes (Codex review of 137031f)

- `grug-far.lua` `<leader>fS`: refuses buffers with `buftype ~= ""`, no name, or no file on disk (an empty `paths` prefill searched the whole cwd). Escapes only spaces (`\ `): `utils.splitPaths` unescapes only `\ `, so `fnameescape` would break names with `[ ] # %` (e.g. `[id].tsx`). Path is `:.`-relative.
- `neo-tree/keep-layout.lua`: closing used the top-level row only (`fixed_columns` returned 0 when the top level was a `col`, e.g. after `botright split`), so free width was wrong and `apply` gave the remainder to the last window. `capture` now finds the tree's parent row in `winlayout()` (`parent_row`), scales only that row's scalable leaves, and stores `free_after = row width - fixed + tree width + 1`; `restore` uses it. Open path unchanged (neo-tree opens as a top-level sidebar). pty test, 200 cols: 120/79 → tree 95/63 → `botright split` → close → 120/79 (old code: 95/104); plain open/close still exact.
- `autocmds.lua` placeholder cleanup: only when started with one directory argument, waits past the directory buffer itself, and removes its autocmd after the first real file (`return true`). pty test: `nvim .` placeholder reused/removed, a later `nvim_create_buf(true, false)` buffer survives.
- README: Dbee → dadbod requirements, Bufferline removed, all parsers, kulala-fmt, Comment.nvim keys, link to AGENTS.md. MIGRATION_NOTES header marks the file as historical.

## 8n. CONFIG_GUIDE.md and lost private-use icons

- `CONFIG_GUIDE.md` written from a full read of every file plus a pty session dump (`nvim_get_keymap` per mode with callback `debug.getinfo` sources, buffer-local maps on Lua/HTTP/SQL buffers, loaded plugins after VeryLazy, user commands, config augroups) and lazy's plugin table (80 plugins: 68 on, 11 off, image.nvim conditional). AGENTS.md: keep it current before each commit.
- Found while verifying: BMP private-use glyphs (U+E000–U+F8FF) were dropped when files were written by the assistant. `blink-cmp.lua` had `copilot = ""`, `lsp = ""`, lspkind `Copilot = ""` (nvim-cmp.lua still had U+F113 / U+EB50). `alpha.lua` had 9 empty button icons. Restored by code point: blink copilot/Copilot U+F113, lsp U+EB50; alpha e U+F15B, r U+F06D, s U+F0E2, n U+E702, l U+F126, c U+F013, m U+F0AD, h U+F21E, q U+F011 (4-byte U+F0000+ icons were intact). Per-file non-ASCII byte counts vs e70dfa0 checked: other differences are moves (diagnostic signs → diagnostics-commands.lua) or API migrations (winsep `symbols` → `border = "bold"`), not losses.

## 8o. Treesitter start requires highlight queries

- Symptom: `~/.tmux.conf` had no colours. `lazy/nvim-treesitter/parser/` (untracked, 249 MB) holds 320 parsers built by the old master branch; nvim-treesitter main installs to `site/parser`, which comes first on the runtimepath, so most languages use the new parsers. Only-old parsers: blueprint, fusion, hlsplaylist, ipkg, jsonc, kulala_http, muttrc, norg, problog, prolog, robots, tmux, verilog, zathurarc. main dropped hlsplaylist/muttrc/tmux/zathurarc in 78bebef1 (2026-07-18, upstream removed generated files). For those, `language.add` succeeded and `vim.treesitter.start` disabled regex syntax although no `highlights` query exists.
- Fix (`nvim-treesitter/nvim-treesitter.lua`): skip `vim.treesitter.start` when `#vim.treesitter.query.get_files(lang, "highlights") == 0`, so `syntax/<ft>.vim` stays active. Not affected: jsonc (`get_lang("jsonc") == "json"` via nvim-treesitter), verilog (→ systemverilog), kulala_http (Kulala installs its queries into `site/queries`).
- The old parser folder is kept: Kulala's `kulala_http.so` exists only there.
- Test: `.tmux.conf` → treesitter off, `b:current_syntax = tmux`; `.jsonc`, `.lua`, `.http` → treesitter on.

## 8p. Lazy checker without notifications

- `configs/lazy.lua`: `checker = { enabled = true, notify = false }` (was `{ enabled = true }` since the first commit). Since the version rule moved most plugins to their default branch (sections 8d/8j), the hourly check (`frequency = 3600`) found updates on nearly every start and notified. Verified: `require("lazy.core.config").options.checker` → enabled true, notify false.

## 8q. smart-splits.nvim v3 + backend-tmux

- New `plugins/smart-splits/{init,smart-splits}.lua`: `smart-splits-nvim/smart-splits.nvim` `version = "^3.0.0"` (docs), `lazy = false` (docs: the tmux backend sets the pane option `@pane-is-vim` on load; lazy-loading leaves tmux owning `<C-hjkl>`), dependency `{ "smart-splits-nvim/backend-tmux", main = "smart-splits-backend-tmux" }` (default branch, no releases). opts: `mux = { backend = "smart-splits-backend-tmux", warn_if_unusable = false }` (outside tmux it otherwise notifies "none of the configured backends detected" on every start), `resize = { amount = 1 }` (previous step), `move.at_edge` default `wrap`.
- Keys in `M.keys`: `<C-h/j/k/l>` (n, x) → `move_cursor_*`; `<C-S-h/j/k/l>` (n) → `resize_*` (directional: moves the border towards the key, previously `:vertical resize ±1` / `:resize ±1`). `configs/mappings.lua` lines commented with a note.
- tmux side (in `~/.tmux.conf`, outside the repo): `bind -n C-h if -F '#{@pane-is-vim}' { send-keys C-h } { select-pane -L }` etc.; resize bound as `C-S-H/J/K/L` because iTerm2 with extended keys sends Ctrl+Shift+h as `ESC[27;6;72~` (tmux name `C-S-H`).
- Tested in a pty tmux with the user's config and iTerm2's codes (`ESC[27;5;108~` = Ctrl+l, `ESC[27;6;76~` = Ctrl+Shift+l): split→split inside Neovim, Neovim edge→tmux pane, tmux pane→Neovim, resize inside Neovim, resize of tmux panes from a shell pane. Outside tmux: headless moves/resizes, no warning.

## 8r. image.nvim inside tmux

- `plugins/image/init.lua` `image_backend()`: sixel also when `vim.env.LC_TERMINAL == "iTerm2"` (inside tmux `TERM_PROGRAM=tmux`; the user's tmux global environment has `LC_TERMINAL=iTerm2`). image.nvim's sixel backend wraps output in tmux passthrough (`utils/tmux.lua`, needs `allow-passthrough on`, set in `~/.tmux.conf`).
- Headless check: plain iTerm2 → enabled/sixel; `TERM_PROGRAM=tmux LC_TERMINAL=iTerm2` → enabled/sixel; tmux without LC_TERMINAL → disabled. Visual check in a real tmux pane by the user.
- Found while testing: image.nvim had no load trigger (only as a neo-tree dependency on VeryLazy), so a picture given on the command line was read before the plugin's `BufWinEnter` hijack existed (raw bytes; `:e` later worked). Added `event = { "BufReadPre *.png", … "*.jpg", "*.jpeg", "*.gif", "*.webp", "*.avif" }` (image.nvim's default `hijack_file_patterns`). pty tests: `nvim test.png` → `ft=image_nvim` in plain iTerm2 and inside tmux (server environment with `LC_TERMINAL=iTerm2`).
- Inside tmux the picture was still not shown: the sixel backend wraps the DCS in tmux passthrough (`utils.tmux.escape`, `backends/sixel.lua:132`) but sends the cursor save/move (`ESC[s`, `ESC[y;xH`) unwrapped, so tmux applies them pane-relative while iTerm2 draws at its own cursor; tmux then repaints over it. User test: `magick test.png sixel:-` in a tmux shell pane shows the picture (tmux native sixel; client features include `sixel`). Fix in `image/init.lua` `config`: after setup, when `backend == "sixel"` and `$TMUX`, replace `require("image/utils/tmux").escape` with identity, so tmux receives raw sixel and draws it in the pane (sixel positioning uses no pane offsets). The module must be required with slashes (`image/utils/tmux`): the dotted name is a separate `package.loaded` entry. kitty backend untouched (it also uses `escape`).
- Second tmux issue (left unfixed, user's choice): a float over the picture rows (nvim-notify E21 after `i` in an image buffer) makes the picture disappear. Tried: augroup on `WinClosed` → `nvim_exec_autocmds("WinResized", { group = "image.nvim" })`; in pty traces image.nvim re-sent the sixel after the popup closed, but in the user's real iTerm2 the picture then vanished immediately on `i` and never returned, so it was reverted. The pty harness cannot verify sixel display (its terminal does not advertise sixel, so tmux never forwards images); only the user's iTerm2 can. Note: nvim-notify opens its window without WinNew; the sixel backend flush does `noautocmd mode` (full redraw) before painting.
- Root cause, measured with a pty "terminal" that answers tmux's queries like iTerm2 3.6.10 (DA1 `ESC[?64;1;2;4;6;17;18;21;22;52c`, DA2 `ESC[>64;2500;0c`, XTVERSION `ESCP>|iTerm2 3.6.10ESC\\`) and reports pixel sizes, so tmux enables `sixel` for it and forwards images; "tmux still holds the image" checked via `refresh-client` (tmux re-sends held images): tmux drops a sixel image as soon as Neovim rewrites any cell in its area (popup close, buffer switch, opening the image after another file), while image.nvim keeps `is_rendered = true`, so it never re-sends (`:e!` sends nothing). Options offered: open images in macOS Quick Look inside tmux, keep as is, patch image.nvim's passthrough positioning (fragile), report upstream. User chose to keep it as is (current state: unwrapped sixel inside tmux).

## 8s. tmux files in the repo (reverted)

- New folder `tmux/` (user approved): `tmux/tmux.conf` (moved from `~/.tmux.conf`), `tmux/scripts/tmux-project.sh` (moved from `~/.tmux/scripts/`), `tmux/README.md` (setup on a new Mac). Symlinks: `~/.tmux.conf` → `~/.config/nvim/tmux/tmux.conf`, `~/.tmux/scripts/tmux-project.sh` → repo script. tmux config contains no secrets (checked). Verified: config loads through the link on a private server; `sh -n` on the script. The `FZF_TEST_PICK` test hook was removed from the script. Plugins (`~/.tmux/plugins`) are not in the repo; TPM installs them.
- **Reverted the same day (user):** tmux is a separate app, its config must not live in or link to the Neovim folder. Links replaced by real files again (`cmp`-verified identical), `tmux/` removed with `git rm` (still in history at 7d6085b; no secrets).

## 8t. Claude via claude-agent-acp in Avante and CodeCompanion

- Installed `npm i -g @agentclientprotocol/claude-agent-acp` 0.89.1 (the renamed `@zed-industries/claude-code-acp` / `claude-agent-acp`; both old names are deprecated). Codex was already set up (`codex-acp` 1.13.1, `codex login status` = ChatGPT).
- Auth: claude-agent-acp only advertises terminal login methods to clients that support terminal auth; Avante and CodeCompanion get `authMethods: []` (verified with an ACP `initialize` handshake in a clean env), so CodeCompanion's `_authenticate` falls through and the agent uses the `claude` CLI credentials (Claude Pro after `claude auth login --claudeai`). Its `authenticate` throws for non-gateway methods, so no method is sent. CodeCompanion's `claude_code` adapter would also take `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`) — not used.
- Avante `acp_providers["claude-code"] = { command = "claude-agent-acp", env = { NODE_NO_WARNINGS = "1" } }` (merged with Avante's defaults; its `ACP_PERMISSION_MODE`/`ACP_PATH_TO_CLAUDE_CODE_EXECUTABLE` env are not read by 0.89.1, so permissions go through ACP requests; `auto_approve_tool_permissions = false`). Default provider unchanged (`codex`).
- CodeCompanion: `adapters.acp.claude_code = extend("claude_code", {})`, `interactions.chat.adapter = "claude_code"` (was `deepseek_ollama`, kept commented); inline/cmd/background stay `deepseek_ollama` (docs: ACP adapters work in the chat buffer only); CLI agents gain `claude_code` (`claude`), default agent stays `codex`.
- Note for assistants: inside the Claude desktop app's shell, `ANTHROPIC_BASE_URL` and many `CLAUDE_CODE_*` variables are set by the app itself; the user's shell files and `~/.claude/settings.json` set none of them. Do not mistake them for the user's environment (`claude auth status` in that shell is not representative either).
- Headless check: both plugins load; `resolve("claude_code")` → acp `claude-agent-acp`; Avante acp providers include `claude-code`.

## 8u. Local AI removed, templates added

- User: no Ollama/Qwen/any local AI configured; they run local models with oMLX, llama.cpp or LM Studio (all serve OpenAI `/v1/chat/completions` and Anthropic `/v1/messages`) and will ask when they want one.
- CodeCompanion: removed `adapters.http.deepseek_ollama` and the commented qwen adapters; `interactions.inline/cmd/background` adapter lines removed → plugin default `copilot` (config.lua). Commented templates `local_openai` (`extend("openai_compatible", { env = { url, api_key = "local" } })`) and `local_anthropic` (`extend("anthropic", { url = ".../v1/messages", env = { api_key = "local" } })`).
- Avante: removed the commented `providers.ollama` block; commented templates `local-openai` (`__inherited_from = "openai"`, endpoint `…/v1`) and `local-anthropic` (`__inherited_from = "claude"`, endpoint = host; Avante appends `/v1/messages`), `api_key_name = "cmd:echo local"` (an empty key name makes Avante prompt for a key).
- Ports: oMLX 8000 (secondary sources), llama.cpp server 8080, LM Studio 1234.

## 8v. Review fixes (Gemini review, verified)

- `configs/autocmds.lua`: the `.*` filetype detector skipped buffers whose filetype was already `bigfile` (so the
  `FileType bigfile` handler's `vim.filetype.match({ buf })` could find the real type). On `:e`/`:e!` the filetype is
  still `bigfile` during detection, so the detector returned nil and `:setf <real>` re-enabled Treesitter/LSP (tested:
  `json`, 1 client, highlighter active). Now a module-local `detecting_real_ft` flag is set only around that
  `vim.filetype.match` call (wrapped in pcall). Tested: after `:e!` still `bigfile`, 0 clients, no highlighter.
- `which-key.lua`: `<leader>wk` ignores an empty `input()` result (Esc); `opts.spec` with 18 `group` labels, built from
  the real `<leader>` mappings (headless dump of lazy keys + `nvim_get_keymap`).
- `avante.lua`: `mappings.files.add_current` is only bound in `sidebar.lua` when `behaviour.auto_set_keymaps` is true;
  added `<leader>iaF` to `M.keys` doing the same (`require("avante").get()` → `is_open()` →
  `file_selector:add_current_buffer()`). Gemini's suggested `avante.extensions.nvim_tree` is for nvim-tree, not used.
  `add_current_buffer()` is a toggle: returns true after adding _or removing_ (already listed), false for a buffer
  without a file; the key compares `#selected_filepaths` before/after to report added/removed.
- CONFIG_GUIDE startup list: image.nvim stays in it. It is a `dependencies` entry of neo-tree (VeryLazy), so lazy
  loads it with neo-tree whenever its `cond` is true (tested with `TERM_PROGRAM=iTerm.app`: loaded after
  `lazy.load({ plugins = { "neo-tree.nvim" } })`); the BufReadPre events only make it load earlier for picture files.
- gitsigns descriptions fixed; lualine duplicate `"avante"` in `disabled_filetypes.winbar` removed; the comments on
  `custom_theme.inactive/normal.c.bg` relabelled (commented-out line kept).
- winshift: `enabled = false` → `cond = false`. lazy.nvim docs: `cond` "behaves the same as enabled, but won't uninstall";
  a missing `cond = false` plugin is not installed either (spec lands in `spec.disabled`), so nothing was downloaded.
- Not changed (checked, not a bug): denols — upstream `root_dir` only calls `on_dir` with a non-nil path; neo-tree
  `keep-layout` open path — neo-tree opens as a top-level full-height split, so top-level `fixed_columns` and scaling
  every window (incl. a full-width bottom split) is correct; focus.nvim / dap / fzf-lua / mcphub loading — negligible.

## 8w. Update of 2026-11-12 (lazy + Mason)

- lazy update: 17 plugins changed (avante, copilot.lua, friendly-snippets, fzf-lua, gitsigns, grug-far, kulala,
  mason-lspconfig, neogit, nvim-lint, nvim-lspconfig, nvim-treesitter, nvim-web-devicons, render-markdown, scope,
  telescope, vim-dadbod-completion); `hererocks` re-added to the lock (image.nvim's rock; `rocks.hererocks = true`).
- Avante (159 commits): `windows.wrap` deprecated (warns) → commented out. Deprecated aliases `AvanteToggle`,
  `AvanteACPModels`, `AvanteACPModes`, `AvanteHistory` → `:Avante toggle|acp models|acp modes|resume` (keys updated;
  `M.cmd` still lists the old names, they exist as aliases). ACP moved to the official Rust SDK: new native module
  `avante_acp` (`lua/avante_acp.so`), `make` now always builds all crates with cargo. lazy killed the build at 120 s
  (`git.timeout`, used by lazy's Process for builds too) → ran `make` manually; `configs/lazy.lua` `git.timeout = 300`.
  Tested: all 6 native modules load; `ACPClient:new(Config.acp_providers[x]):connect()` + `create_session()` OK for
  `codex` and `claude-code` (no prompt).
- gitsigns: `show`/`show_commit` reworked (`show_commit X` → `diff --commit X`); not used. `undo_stage_hunk`,
  `toggle_deleted` are long-deprecated but still work without warnings (kept).
- Kulala: backend 1.3.1 → 3.1.0 (auto-download with license); TS/Lua scripting removed; parser rev 630e2b8 →
  1e238f6. `settings.json` had no `parser_rev`, so `is_parser_ver_current()` treated the dylib as externally managed
  and never rebuilt it; removed `site/parser/kulala_http.dylib` → Kulala fetched and built the new one (tree-sitter
  CLI 0.27.2). Tested: ft http → lang kulala_http; request to a local http.server → 200 in kulala_ui.
- nvim-treesitter: `cylc` dropped (`uninstall` refuses unsupported languages → removed `parser/cylc.so`, dangling
  `queries/cylc` symlink, `parser-info/cylc.revision` by hand). `M.build` now calls `update()` with
  installed ∩ `get_available()` (old call kept as comment) — no more "Parser not available" for cylc/kulala_http.
- Mason: 16 updates (see CHANGELOG 27). kulala-fmt 3+ uses kulala-core; Mason's package is
  `pkg:npm/%40mistweaverco/kulala-fmt` (Renovate-bumped, last 4.5.3 on 2026-08-07) but the project moved to
  `@dont-be-evil-company/kulala-fmt` (4.7.0); 4.5.3 downloads `github.com/mistweaverco/kulala-core/.../v0.31.1` → 404,
  every file "Error parsing file". (A 2.11.0 rollback + pin was tried first, then reverted: the owner wants newest
  versions.) Now: Mason kulala-fmt uninstalled, `settings.lua` entry commented, `npm i -g @dont-be-evil-company/kulala-fmt`
  (nvm Node 26 global bin; postinstall blocked by npm's script policy, so kulala-core 1.4.1 downloads on first run into
  the package's `dist/bin`). The new core rejects `name:value` headers without a space ("Unrecognized request block
  line"). conform's built-in `kulala-fmt` formatter resolves it from PATH (`exepath` checked). typescript-language-server 6:
  Node ≥ 22.22.2 (have 26.13.1). Mason's `typos` recipe ships x86_64 for darwin_arm64 (no Rosetta) → uninstalled;
  Homebrew `typos-cli` 1.52.2 (arm64) already on PATH.
- `git.timeout` raised 300 → 900 (cold Avante build ~180 s on M2 Max). `Lazy! build avante.nvim` completes via lazy.
- Real prompts via `ACPClient:send_prompt` ("Reply with exactly the word OK"): codex → "OK" (end_turn, 4 s);
  claude-code → "Authentication required" (claude CLI `loggedIn: false`, login expired); after the owner's
  `claude auth login --claudeai`: claude-code → "OK" (6 s). CodeCompanion `:CodeCompanionChat <prompt>`:
  claude_code → "401 Invalid bearer token": the adapter's `env.CLAUDE_CODE_OAUTH_TOKEN = "CLAUDE_CODE_OAUTH_TOKEN"`
  isn't an existing env var, so `utils.get_env_vars` falls through to the literal string and the `auth` handler exports
  it as the token. Override in `codecompanion.lua`: env value is a function returning `vim.env.CLAUDE_CODE_OAUTH_TOKEN`
  (nil → `auth` returns false → no advertised auth methods → CLI login). Then claude_code "OK" (2 s), codex "OK" (4 s).
- Avante `providers.openai = { auth_type = "subscription" }` (Rig ChatGPT OAuth via auth.openai.com device/browser flow,
  creds in `stdpath("data")/avante/chatgpt/`); model left at Avante's default `gpt-6-luna` (present in
  `rig_client.chatgpt_models()`). Default provider still `codex`; `behaviour.auto_suggestions` still false.
  Tested after the owner's login: `rig_client.start(Providers.openai, …)` → "OK" (complete, 1 s);
  `api.switch_provider("openai")`/back works. `:AvanteSwitchProvider` is now a cmdparse command that always opens the
  selector; a positional arg is only the selector's `default_query` (`--save` persists, `--acp=false` hides ACP).
- Mason registry PR mason-org/mason-registry#17992: `source.id` → `pkg:npm/%40dont-be-evil-company/kulala-fmt@4.7.0`,
  new homepage; tested with `registries = { "file:<clone>" }` (+ yq) in an isolated `install_root_dir`.
- Avante's own `:Avante claude login` uses `rig-claude-cloak` 0.46.0: OAuth against claude.ai/api.anthropic.com only
  (local credential file, no third-party server), but it sends a Claude Code user agent (`claude-cli/2.1.307`) and
  Claude Code billing header — i.e. presents itself as Claude Code. Anthropic's Usage Policy forbids misrepresenting
  the client / routing through consumer subscriptions → not used. `:Avante chatgpt login` uses OpenAI's device-auth
  (auth.openai.com); not used either (codex-acp already works).
- Tested: hover from lua_ls, rust_analyzer, ts_ls, pyright, denols, tombi, solidity, dockerls (+ typos_lsp attach);
  conform formats lua/py/ts/toml/http; flake8, hadolint, codespell run; UI start in a pty: no errors; Kulala GET
  jsonplaceholder + POST httpbin → 200, `<leader>fm` formatted the file.

## 8x. Local AI (oMLX/vLLM, llama.cpp, LM Studio)

- New `lua/alexander/plugins/ai/local_ai.lua` (not a lazy spec: lazy only imports `plugins/*` top level). Tool table,
  `curl --max-time 1` probe with 5 s cache, LM Studio `/api/v0/models` `state == "loaded"` filter (context7: LM Studio
  docs — with JIT `/v1/models` lists all downloaded models and inference loads them), `resolve(id)`, `:LocalAI` picker.
- Avante: `providers` = `openai` (ChatGPT login) + `local_ai.avante_providers()` (`__inherited_from = "openai"`,
  `auth_type = "api_key"` — required, providers/init.lua copies the child's auth_type only when the base is
  subscription —, `api_key_name = "cmd:echo local"`). `ai/init.lua` avante spec now `config = avante.config`
  (setup + `hook_avante`): wraps `avante.api.switch_provider` (used by the `:AvanteSwitchProvider` picker's
  on_select); probes, sets endpoint/model, `rawset(Providers, name, nil)` (providers/init.lua caches `t[k]`, so a
  changed endpoint was otherwise ignored), calls original with `save = false`, then `extra_request_body = {}` (the
  deep merge with the `openai` base otherwise sent `reasoning_effort = "medium"`, `max_tokens = 16384`).
- CodeCompanion: `adapters.http` = `auto_local`, `omlx_vllm`, `llama_cpp`, `lm_studio` (factories extending
  `openai_compatible` with per-tool url and model; its own `get_models` cache is module-global, so not used).
  `auto_local` with no server and a Copilot login returns `extend("copilot")` (resolve keeps the key as name; url is
  api.githubcopilot.com). `interactions.inline/cmd/background.adapter = "auto_local"` (was: unset → copilot).
  Option A (friendly pre-checks: wrappers around `codecompanion.inline`/`.cmd` and `Chat:change_adapter`, a
  `CodeCompanionRequestFinished` cache reset, Avante "stay on current") was built and tested, then replaced by option B
  at the owner's request: no CodeCompanion hooks (`config` removed from the spec), plugins' own errors when nothing
  runs. Kept: one Avante wrapper for model/endpoint only (rig_client: "Provider model is not set"; oMLX
  `ChatCompletionRequest.model: str` is required, so the field can't be omitted).
- Per-request check (2026-11-13, owner's "option 2"): a model chosen earlier may be unloaded later, and oMLX's
  `pool.get_engine` would load it again (evicting others; no setting forbids it; `SubKeyEntry` has no model limits).
  `M.models(tool, fresh)` / `M.resolve(id, current, fresh)` (keep `current` if still loaded). Avante wrapper moved from
  `avante.api.switch_provider` to `avante.libs.rig_client.start` (called by `llm.request` for every non-ACP request):
  identifies local providers by `rawget(Providers, id) == provider`, sets endpoint/model/`extra_request_body = {}` on the
  cached provider, or `handler_opts.on_stop({ reason = "error" })` + return nil (rig_client's own error path). CodeCompanion
  adapters: `handlers.setup` re-checks (`http.lua` `prepare_adapter` runs setup on a copy before `merge_body`, which
  reads `adapter.parameters`), sets `parameters.model`, returns false when nothing is loaded, else calls
  `openai_compatible`'s setup. Tested with a fake oMLX switching A → B → none mid-session: Avante A, B, nothing sent;
  chat A, B, nothing sent ("Failed to setup adapter"); inline C — every request named a loaded model.
- oMLX (source: Homebrew `omlx` HEAD-17fce1d, `server.py`): `/v1/models` lists all available models (no load
  state) and `pool.get_engine` loads on demand; `/v1/models/status` returns `models[].loaded`. `omlx_vllm` now uses
  `loaded_api = "/v1/models/status"` (vLLM: 404 → falls back to `/v1/models`). `model.model_fallback` (off here)
  would swap an unknown model for oMLX's default model (loading it). Auth: `auth.api_key` set,
  `skip_api_key_verification = true` + host 127.0.0.1 → requests without the key are accepted. Tested with fake
  servers: loaded model chosen over an unloaded one; none loaded → message; vLLM-like → served model.
  `engine_pool.get_status()` sorts by id and reports `is_helper` (draft models loaded beside the main one),
  `engine_type` (`batched`/`vlm` chat; `embedding`, `reranker`, `decision`, `audio_*`), `last_access`. Detection skips
  helpers/non-chat and sorts loaded chat models by `last_access` desc (tested: helper, embedding, unloaded ignored;
  most recent of two chosen).
- `configs/mappings.lua`: `:LocalAI`, `<leader>il`.
- Tests (fake OpenAI-style servers in Python, no model loaded; real config): no startup notify; inline soft message
  (Copilot hidden via `CODECOMPANION_TOKEN_PATH`); chat `ga` and Avante keep current when down; llama.cpp model
  detected, Avante request "OK" without extras; `auto_local` 8080 → 8000 after restart of servers; LM Studio picks
  `loaded-model` not `big-not-loaded`; `:LocalAI` list/pin → inline request to :1234; servers killed → soft message.
  Inline replies from the fake server failed to parse (plain text instead of CodeCompanion's format) — expected.

## 8y. Own tool installer (`lua/alexander/tools`)

- New `lua/alexander/tools/{init,list,health}.lua`; `require("alexander.tools").setup()` in `lua/alexander/init.lua`
  after options (PATH = tools/bin : mason/bin : original; commands). Mason opts `PATH = "skip"`; `:MasonInstallAll` /
  `:MasonReinstallAll` creation commented out. `mason-lspconfig/init.lua`: `M.enable_found()` — `vim.lsp.enable` for
  approved servers whose `vim.lsp.config[s].cmd` is a function or an executable on PATH (mason-lspconfig v2
  `automatic_enable` only covers Mason-installed packages, so our/system servers never started).
- Recipes checked against the latest releases (gh): Mason's registry was stale for hadolint (lowercase
  `hadolint-linux-*`/`-windows-*` now) and lua-language-server (no linux-x64-musl). typos-lsp Windows zips keep the exe
  in `target/<triple>/release/`. circom-lsp: Intel-only builds.
- Async details: `vim.system` exit callbacks are fast events — `vim.fn` there throws (E5560) and silently stopped the
  chain; callbacks are wrapped in `vim.schedule_wrap`. Windows: `npm` via `cmd.exe /c`; GNU tar from Git for Windows
  (`/usr/bin/tar`) reads `C:` as host → use `%SystemRoot%\System32\tar.exe`. GitHub API (unauthenticated: 60/h per
  IP) returned 403 on CI → newest tag from the `releases/latest` redirect (`curl -sSIL -w %{url_effective}`).
- TypeScript: `typescript@latest` is 7.0.2 (native; no `lib/tsserver.js`) → typescript-language-server 6.1 fails
  ("Could not find a valid TypeScript installation"). Switched the server to nvim-lspconfig `tsc` (`tsc --lsp
--stdio`, cmd function prefers a `--lsp`-capable tsc on PATH); list entry `typescript`; ts_ls entries commented.
- Tests: macOS (NVIM_TOOLS_DIR scratch): every install path, update, uninstall → Mason fallback, `lua_ls` from our copy,
  full config attaches `tsc` + hover. Docker Ubuntu 24.04 arm64/amd64 fresh: health lists npm/uv/unzip with hints;
  19/19 (arm64: circom-lsp "no download"). Parallels Windows 11 ARM: installs OK; its `prlctl exec` channel hung when
  nvim was started via `Start-Process` (test harness). GitHub Actions (`.github/workflows/tools-test.yml`, branch
  `tools-installer-test`): windows-latest, windows-11-arm, ubuntu-latest, macos-latest — install all, start each tool by
  name, `lua_ls` + `tsc` initialize.

- Whole-config CI (`.github/workflows/config-test.yml`, `.github/config-test/run.lua`) first run: all 4 OSes installed and
  loaded 70 plugins; lua_ls/tsc/pyright attached, Treesitter + conform OK. Failures and fixes: (1) rust_analyzer "quit
  with exit code 1" everywhere — runners have rustup's proxy `~/.cargo/bin/rust-analyzer` (component not installed), so
  `:ToolsInstall` saw it and skipped ours (18/19) → list field `verify = true` + `works(path)` (`--version` exit 0,
  cached) in `status()`; broken copy ignored (`st.broken`, health warns). (2) windows-11-arm: no `make` → fzf-native not
  built → `telescope.load_extension("fzf")` threw in telescope's config → `pcall` + INFO notice. (3) `:checkhealth lazy`
  ERROR "hererocks … luarocks not installed" (nothing needed a rock on CI) → `rocks.enabled = false` (rockspec deps:
  image.nvim `magick` only; unused with `magick_cli`). Test: lazy keeps no task logs after `build({wait=true})`, so build
  results are checked by artifacts (`require("avante_acp")`, parsers via `vim.treesitter.language.add`,
  `build/libfzf.{so,dll}`, `require("luasnip-jsregexp")`); LSP failure prints the lsp.log tail. Test-only
  `NVIM_TS_PARSERS` env in `nvim-treesitter.lua`.

- Later: tools without an asset for the platform → `M.available(tool)` false → skipped by install-missing/all, `–` in
  `:Tools`, health info (was "failed" on Linux ARM for circom-lsp). Test matrix: GitHub workflows Windows only
  (windows-latest, windows-11-arm); macOS in a Tart VM (tart 2.42.0 from its GitHub release, `~/Applications/tart.app`,
  `~/.local/bin/tart`; image `macos-tahoe-base` 27 GB download / ~33 GB on disk in `~/.tart`), Linux in Docker. Results
  (2026-11-26): Windows x64/ARM, macOS 26 VM, Linux arm64 — whole config ALL PASSED (Windows ARM: LuaSnip jsregexp not
  built, optional); Linux amd64 under emulation: all passed except Avante's cargo build (cut off; passed on GitHub's real
  x64 Linux).
- lua_ls warnings cleared (2026-11-26), checked in the real editor (lua_ls + lazydev) on every changed file and on the
  files the CLI check `lua-language-server --check` flagged: `---@return` split into one line per value
  (`tools.platform`), `find_in` → `string|nil`, `os.date(...)`/`vim.fn.argv(0)` cast with `--[[@as string]]`
  (tools, nvim-treesitter, configs/autocmds, neo-tree), `denols.root_dir` cast to function, local_ai `base_setup` nil
  check and `state` as if/elseif, lspkind `symbol_map` (blink-cmp, nvim-cmp) `---@diagnostic disable-next-line:
missing-fields` (lspkind's `SymbolMap` type marks every kind required), test scripts mark their `vim.notify`
  overrides. New files formatted with stylua. Left as is: hints/info only (telescope unused locals, typos note).

## 8z. Update 2026-11-29

- `lazy.check()` listed 16 plugins; all but barbar updated with `lazy.update({ plugins = … })` (barbar's spec has
  `dir = ~/projects/lua/barbar.nvim` + `commit = a4965…`, so lazy wanted to check the fork out at the old pin — skip it
  until the fork is pushed and the pin moved). Upstream romgrk/barbar has nothing new beyond the local merge.
  `hererocks` dropped from lazy-lock.json (rocks disabled, CHANGELOG 29).
- Avante 79 commits. Relevant: `6ac5ace refactor(providers)!` — `providers.openai` now `use_response_api = true`,
  `support_previous_response_id = true`, `extra_request_body = {}` (was `copilot_use_response_api`, i.e. Responses only
  for GPT-5/6, plus max_completion_tokens 16384 / reasoning_effort medium). The local providers inherit from `openai`
  → `resolve_api_route` gave "responses"; `local_ai.avante_providers()` now sets `use_response_api = false`,
  `support_previous_response_id = false` → "chat". Checked: fake llama.cpp on :8080 saw `GET /v1/models`,
  `POST /v1/chat/completions model=fake-model`, stop "complete" (through the hooked `rig_client.start`, still
  `M.start(provider, prompt_opts, handler_opts, on_response_headers, session_ctx)`). openai (ChatGPT login) left on
  upstream defaults (Responses, no fixed reasoning effort); real tiny prompt → "OK".
  `5ecf022 refactor!` removed `:AvanteSwitchSelectorProvider` / `:AvanteSwitchInputProvider` and the dressing input
  provider → both commented out in `avante.lua` `M.cmd`; `selector.provider = "telescope"` still valid.
  `7fed9d1 refactor(acp)!` — history keeps only ACP provider + session id + cwd and restores the last session on
  start; `:Avante resume` shows only the current provider's sessions. `18f470e` `:AvanteModels [timeout]` →
  `--timeout` (not used here). `6da5637` ACP SDK 5.4, custom transport removed: real prompt through `codex-acp` and
  `claude-agent-acp` with `ACPClient` (connect → session/new → prompt) → "OK", stop `end_turn`. Build output now
  goes to `lua/*.so` (Makefile `BUILD_DIR := lua`); `avante_acp` / `avante_llm` load. All option names in our opts
  still exist in the new `config.lua`.
- nvim-treesitter: `feat(csharp)!` parser v0.24.0, zsh/systemverilog/… updated; parsers rebuilt by the build step;
  the config has no custom queries. nvim-lspconfig: of the enabled servers only `rust_analyzer` changed (sysroot via
  `rustc --print sysroot`, cached; workspace root cached). Kulala 8.0.1 requires core 3.1.1 →
  `require("kulala.backend").ensure_installed()` downloaded it (checksum-verified). fzf-lua added `ctrl-/`,
  `ctrl-\` (fzf) / `<C-/>`, `<C-\><C-\>` (builtin) — old F-keys kept. telescope-frecency: fixes for telescope's
  `ui_select` confirmation and telescope `next` (`utils.file_extension`).
- Mason: prettier 3.10.1 (release notes: fixes/new syntax only, no option changes), rust-analyzer 2026-11-23, tombi
  1.11.3, typescript-language-server 6.1.0. Global npm packages used by the config were current; Neovim 0.12.6 latest.
- Checks: `:checkhealth avante lazy render-markdown kulala telescope vim.lsp` (no new problems; lazy warns about the
  empty `site/pack/core` from 2026-10-11, render-markdown about optional LaTeX converters), UI start in a pty with a
  file and with the start screen (no messages besides the pty's E1568).
- Installer split (2026-11-29, after graphify showed `tools/init.lua` with cohesion 0.10): `init.lua` (856 lines) →
  `init.lua` (entry/facade: same public fields and functions — `list root bin mason_bin log_file platform rosetta
find_in hint prerequisites receipt status available install update uninstall open setup` — forwarded lazily, so
  health.lua and the CI scripts are unchanged), `util.lua`, `platform.lua` (`keys()` = old `platform_keys`,
  `missing(programs)`), `status.lua`, `launchers.lua`, `operations.lua`, `window.lua`, `sources/{init,npm,pypi,github}.lua`.
  Source interface: `name`, `needs(tool)`, `available(tool)`, `latest(tool, cb)`, `install(tool, cb)` → `cb(nil,
{ version, bins })`, optional `uninstall`; operations writes `receipt.json` (`source = source.name`) for every source
  (github no longer writes its own; `already_written` flag gone). `.tgz` now also counts tar as needed. Window:
  tools sorted by name, `–` explained in the header; refreshed via `package.loaded["alexander.tools.window"]`.
  list.lua sorted: groups A–Z, tools A–Z inside (comments move with their entry; recipe contents compared equal
  before/after). Tests: lua_ls clean, stylua clean, every module loads, real install into a temp `NVIM_TOOLS_DIR` of
  prettier (npm), codespell (PyPI), lua-language-server (.tar.gz), stylua (.zip), rust-analyzer (.gz), hadolint
  (plain file) — all run; update → "up to date"; uninstall of the PyPI tool removes uv's copy; window renders;
  `:checkhealth alexander.tools` no warnings. Windows not re-run (needs a push to `tools-installer-test`).
- graphify (code knowledge graph, tried 2026-11-29 – 12-04) removed on the owner's request: Lua plugin specs gave its
  code pass almost nothing and every refresh re-read the long docs (~280k tokens). `graphify-out/` and its `.gitignore`
  line are gone; the graphify tool/skill outside this repo is untouched.

## 8za. Update 2026-12-04 (newest everything; version-pin rule)

- Rule from the owner: no pins unless the plugin's docs require one; remaining pins get the comment "Pinned because
  the docs ask for it. On every update: check for a newer major version (or branch) and migrate." lazy's update
  check stays inside a semver range, so on every update also compare pinned majors with the newest tag
  (`git ls-remote --tags`). Changes: codecompanion `^19.0.0` → `^20.0.0` (its install doc at v20.5.0 still says
  `^19.0.0` — stale; intent = current major); nvim-surround pin commented out (README: optional, "omit to use main for
  the latest features"); blink.compat `2.*` → `*` (README: `'*'` with blink.cmp on its newest release). Kept with the
  note: blink.cmp `1.*` (prebuilt fuzzy binary needs a release tag; 2.0 unreleased — newest tag v1.10.2), LuaSnip
  `v2.*`, smart-splits `^3.0.0`, window-picker `2.*`, neo-tree `v3.x` (newest tag 3.42.0, no v4 branch), harpoon
  `harpoon2`, nvim-treesitter / textobjects `main`. mini.icons / toggleterm `*` unchanged.
- lazy.check: 17 (barbar again a no-op from = to 3aa77e1 → skipped; the user pushed the fork and set the pin).
  Updated 19 (incl. codecompanion → v20.5.0, nvim-surround → main, blink.compat), no errors; Avante rebuilt.
- CodeCompanion 20 (doc/configuration/upgrading.md "v19.27.0 to v20.0.0"): `openai` = Responses API (old one
  `openai_legacy`); `openai_compatible` still extends `openai_legacy` (chat completions) and is flat-format — our
  local adapters keep the flat `handlers.setup` (deprecated but supported; adding `lifecycle` would mark the adapter
  as nested and the flat form_messages/chat_output of openai_compatible would be ignored). Inline uses the
  `edit_file` tool (model must support tool calling; default inline adapter copilot gpt-5.4-mini → "unusable on
  Copilot's free and student plans" per upstream; our `auto_local` chain unchanged, the plugin's own error applies).
  New shared keymaps accept_hunk `ga` / reject_hunk `gr` / undo_hunk `u` (inline diff only; chat change_adapter is
  still `ga`). fetch_webpage + `/fetch` default adapter markitdown (runs `markitdown <url>`) → tools recipe
  `markitdown` (pypi). web_search → DuckDuckGo. Removed options/handlers not used here. `cli(prompt, opts)` /
  `toggle_cli()` unchanged. 20.0.1 fixed claude_code: `setup` clears `CLAUDE_CODE_OAUTH_TOKEN` when it equals the
  variable name → our env override commented out. Tests: adapters resolve (claude_code, codex acp; auto_local →
  copilot when no local server; omlx_vllm / llama_cpp / lm_studio http); chat via `require("codecompanion").chat({
params = { adapter = … }, user_prompt = …, auto_submit = true })`: llama_cpp against a fake server → GET
  /v1/models, POST /v1/chat/completions model=fake-model, reply streamed; claude_code real prompt → "OK".
- Avante (7): f506130 Keenable web search on by default (no key; queries go to Keenable; disable with
  `disabled_tools = { "web_search_keenable" }`) — kept on the owner's word ("use its defaults"); cancel notice,
  error handling, ACP header fixes. Local provider via fake server → chat completions, "complete". Native modules
  load; `rig_client.start` unchanged.
- conform c5fc174: Neovim 0.12.6+ `apply_text_edits` drops a trailing empty line for edits past EOF → anchored to
  the last line (fix only). gitsigns 8ea60d7: diff panel Unstaged/Staged sections (diffthis unchanged). Kulala
  8.1.1 → core 3.2.1 (`ensure_installed`, checksum). render-markdown 8.15.0 (features/fixes only). dadbod-ui:
  jq query-buffer mappings (`g:db_ui_disable_mappings_jq`). nvim-treesitter: faust 2.0.0 parser (breaking for custom
  faust queries; none here), menhir fork; parsers rebuilt by the build step.
- Installer fix (`sources/pypi.lua`): install = PyPI JSON → `uv tool install --force --upgrade --python
<requires_python> <pkg>==<version>`. Before, uv resolved against its default Python 3.15 and silently took
  markitdown 0.0.2 (0.1.10 requires <3.15). Verified in a temp NVIM_TOOLS_DIR: markitdown 0.1.10 on Python 3.14,
  codespell 2.4.3 / black 26.10.1 / flake8 7.5.0 = PyPI newest. Then on the owner's tools: `update()` → prettier
  3.10.2, rust-analyzer 2026-11-30, tombi v1.11.4; `install({"markitdown"})` → 0.1.10. Mason: rust-analyzer
  2026-11-30 (only update).
- Neovim 0.12.7 (15 commits: security fixes in trust/rmd syntax, LSP diagnostic refresh, LSP cmd cwd = root_dir) —
  already installed and used by the owner (bob 4.3.0); 0.12.6 no longer installed, 0.11.7 kept. Global npm (ACP
  adapters, kulala-fmt/kulala-ls), Codex CLI 0.174.0, Claude Code, tree-sitter 0.27.2: current.
- Checks: health (lazy, avante, codecompanion, render-markdown, kulala, conform, vim.lsp, nvim-treesitter,
  alexander.tools): only the known site/pack/core + optional LaTeX warnings; UI start (pty) with a file and with the
  start screen: no messages besides the pty's E1568.

## 8zb. Windows ARM + WSL (Surface Pro X2 Elite); local AI addresses (2026-12-04)

- Avante on Windows: `build` = `Build.ps1 -BuildFromSource (cargo on PATH ? true : false)` (old line commented).
  README's `-BuildFromSource false` downloads release assets for `lua/avante/version.lua` (0.5.0, 2026-10-31) while
  `version = false` follows main (157 commits later; Rust changes 597bac5, a8caadc, cefa4df, 6da5637 ACP SDK 5.4,
  6ac5ace routing, feb10ad) → Lua/native mismatch risk on Windows only (unix `make` always compiles). Build.ps1's
  source path: `cargo build --workspace --release --no-default-features --features=luajit`, copies
  `crates/*` → `lua/<crate>.dll`. Releases do ship windows-aarch64 zips. Surface: VS Build Tools 2026 ARM64 C++
  present; Rust (rustup, aarch64-pc-windows-msvc) was missing on Windows.
- Kulala on Windows ARM: `kulala.backend` builds `kulala-core-<os>-<arch>` (`ARM64` → `aarch64`); releases/checksums
  have only `windows-x86_64.exe`. `kulala.lua` `M.config` → `use_x64_core_on_windows_arm()` (via
  `alexander.tools.platform.platform()` = win/arm64) wraps `backend.get_release_bin_name` (every download/checksum
  use goes through it) → `-windows-x86_64` (keeps `.exe`), unless the checksum list has the native name. Kulala's
  own `platform()` has an unrelated `os_name == "macos"` slip (it's "darwin"; harmless).
- Other ARM checks: blink.cmp has `aarch64-pc-windows-msvc.dll`; magika (markitdown dep) 1.0.3 has a py3-none-any
  wheel, onnxruntime 1.32 has win_arm64 wheels; our tools passed on windows-11-arm in Nov.
- local_ai.lua hosts (first an env-variable version — NVIM_LOCAL_AI_HOST / _<TOOL>_URL / _API_KEY — replaced the same
  day: the owner wants no per-device settings and nothing outside the config folder): `M.tools[].url` → `port`;
  hosts from `stdpath("config")/local-ai.json` (git-ignored; `local-ai.example.json` committed), re-read on mtime/size
  change, invalid entries skipped with one warning. Host kinds: address (tool ports) / url + tool (required, so the
  loaded-model check of that tool is used — a bare url would let LM Studio JIT-load) / urls map. Mode "auto" (THIS =
  127.0.0.1 first, then hosts in file order) | "local" | host name, persisted per machine in
  `stdpath("state")/local-ai-host.json`; removed host → auto. `M.resolve` returns tool, model, place; cache keyed
  `<host>|<tool>`. Keys: session (`:LocalAI key`, inputsecret, memory) > `api_key` > `api_key_env`; curl `-H @-` stdin;
  Avante: the hook sets `provider.parse_api_key` (providers/init.lua only installs its env reader when absent) and the
  endpoint; `api_key_name` stays `cmd:echo local` (Avante runs `cmd:` through the shell → fine on Windows);
  CodeCompanion `setup` sets `env.url` + `env.api_key` (runs on the per-request deepcopy before `get_env_vars`).
  `write_settings` writes one host per line, keeps other top-level fields, chmod 0600 (not on Windows).
  `:LocalAI host [auto|local|<name>|add <name> <address|url> [tool]|remove <name>|edit]`, `:LocalAI status`,
  `:LocalAI key [host]`, completion. Tests (fake servers :8080 = this computer, :18080 = a host; temp settings file
  and XDG_STATE_HOME): no file → nothing; `host add remote http://127.0.0.1:18080 llama_cpp` → file (0600) and both
  plugins answer from :18080; auto with :8080 up → local wins; `host remote` → remembered in a new Neovim; `api_key` in
  the file → "Bearer secret-xyz" on GET+POST; `host auto` + `host remove` → empty list; address host `localhost`;
  invalid host skipped. Earlier env-variable tests (per-tool URL, switch inside an open chat) still hold for the same
  setup path. lua_ls clean.
- Surface results (run by the Surface's Claude): WSL Ubuntu aarch64 — Lazy restore, `make` build (fresh lua/*.so,
  cargo 1.100.1), tools (markitdown 0.1.10), kulala-core-linux-aarch64 3.2.1, config-test ALL PASSED. Windows ARM64 —
  rustup stable-aarch64-pc-windows-msvc installed; `Build.ps1 -BuildFromSource true` failed in aws-lc-sys 0.45.0
  (MSVC cl.exe on stdalign_check.c, then LNK1181 for chacha-armv8.o). aws-lc-sys builder (cc_builder.rs): for
  aarch64-pc-windows-msvc it looks for clang-cl (`find_clang_cl`) and warns "requires clang-cl. Install the 'C++
  Clang Compiler for Windows' component"; `AWS_LC_SYS_NO_ASM` panics in release builds. Upstream's own windows-aarch64
  assets are cross-built on windows-latest (x64, clang preinstalled) with the same Build.ps1. → Surface needs the VS
  component Microsoft.VisualStudio.Component.VC.Llvm.Clang; health.lua checks clang-cl on win/arm64 (PATH, else
  vswhere `-find VC\Tools\Llvm\**\clang-cl.exe`). The failed build left the old prebuilt DLLs + lua/.tag and no
  avante_llm.dll (the v0.5.0 Windows zip lacks it) — config-test's Avante check now requires avante_acp AND
  avante_llm. Kulala: `ensure_installed` prompted for the license token (none on that Windows yet) and blocked the
  headless run; nothing downloaded, so the x86_64 fix is still unverified there. rustup's `~/.cargo/bin/rust-analyzer.exe`
  proxy (component not added) → health now reports a broken system copy as info when another copy is active.
  LuaSnip jsregexp not built on Windows (README: needs gcc/clang + make and `%GIT%\bin` on PATH for sh.exe).
- Windows re-run: with clang-cl installed aws-lc built, then ring 0.17.14 failed: cc-rs ran plain `clang` (LLVM-MinGW's
  was first on PATH) without the MSVC environment → "'assert.h' file not found". New `ai/avante/build-windows.ps1`
  (Windows `build` runs it via `powershell -NoProfile -ExecutionPolicy Bypass -File`, cwd = plugin dir): no cargo →
  `Build.ps1 -BuildFromSource false`; else vswhere → `Enter-VsDevShell -Arch/-HostArch arm64|amd64` (retry without
  -HostArch) → prepend `VC\Tools\Llvm\<ARM64|x64>\bin` → `Build.ps1 -BuildFromSource true`; exit code passed on.
  LuaSnip jsregexp built on the Surface (LLVM-MinGW + make). health: clang-cl OK; rust-analyzer proxy now info.
  Kulala token: Windows path %LOCALAPPDATA%\kulala-core\license-token (Mac: ~/Library/Application Support/kulala-core/,
  Linux: $XDG_DATA_HOME or ~/.local/share/kulala-core/); copied machine-to-machine without displaying it.
- Windows round 3: the build string had quotes around the script path → PowerShell got them literally ("Illegal
  characters in path"): lazy's B.shell spawns `cmd.exe /c <string>` and libuv escapes inner `"` as `\"`, which cmd.exe
  passes through. Now no quotes; `fnamemodify(path, ":8")` (8.3 short form on Windows, no spaces). Kulala 3.2.1 core
  downloads (x86_64 under emulation; `--version` prints a literal "${VERSION:-dev}"), but HTTPS fails: curl (60)
  "no trust anchors configured" / "unable to get local issuer certificate". `kulala.lua` `ca_bundle_on_windows()`
  sets SSL_CERT_FILE and CURL_CA_BUNDLE (both; unknown which the core honours) to Git for Windows' bundle
  (`<git>/{mingw64,clangarm64}/etc/ssl/certs/ca-bundle.crt` or `usr/ssl/certs/ca-bundle.crt`, from `exepath("git")`
  or %ProgramFiles%\Git) when neither is set — process-wide on Windows (the bridge passes `vim.fn.environ()`).
  WSL clipboard: Neovim's provider tries `$DISPLAY` + xclip before win32yank and WSLg sets DISPLAY → options.lua sets
  `g:clipboard = "win32yank"` (built-in entry, resolves the WSL symlink) when `has("wsl")` and win32yank.exe exists.
  image.nvim: `image_backend()` returns nil on `has("win32")` (WT_SESSION had selected sixel; native Windows → "unsupported
  OS — cannot query terminal size").
- Round 3 results (Surface): Windows — build-windows.ps1 ran ("Visual Studio environment: …\18\BuildTools (arm64)"),
  cargo release build 1m58s, all six lua\avante_*.dll fresh (avante_llm 25.7 MB); config-test ALL PASSED (warnings only
  for missing CLIs: magick, codex, codex-acp, claude, claude-agent-acp). Kulala: SSL_CERT_FILE/CURL_CA_BUNDLE =
  Git's clangarm64 bundle; still failing until the kulala-core daemon started before the variables existed was stopped
  (kulala_core_daemon.lua reuses a running daemon via its meta file unless it is older than the exe) → GET httpbin
  status 200 (curl/8.19.0). Which of the two variables the core honours wasn't isolated. WSL — config-test 0 warnings,
  Kulala 200 without CA variables, clipboard both ways incl. tmux and SSH. build-windows.ps1 now deletes lua\.tag
  after a successful source build (check pending until the user's Neovim releases the DLLs).

- 2026-12-06 Avante model lists: local providers get `list_models = local_ai.avante_models` (Avante deep-extends the
  provider config over the `openai` module, so it replaces `openai:list_models`, which returned the server's plain
  `/v1/models` = every oMLX model on disk). It returns the loaded models of the server `resolve()` would use, named
  `<provider>/<model>` so `--all` has no duplicate ids; nothing loaded → the unavailable message and `{}`. Avante keeps
  model lists per session (`list_models_cached_result` + `provider._model_list_cache`); `avante.lua`
  `M.fresh_model_lists()` wraps `avante.model_selector.open` to always pass `no_cache = true` (= `:AvanteModels
--no-cache`; covers `<leader>iam`, `:AvanteModels`, `/models`). `no_cache` is read only in model_selector.lua
  (lines 40/45), never on the request path. Avante's own `select_model` key is skipped because lazy already maps
  `<leader>iam` (`Utils.safe_keymap_set` filters keys lazy has). Tested with a fake oMLX (2 models, 1 loaded, then 2,
  then 1): list follows within one session; picked model used; unloaded pick falls back to the loaded one.
  **Changes Avante's default behaviour (deliberate, owner's choice).** Undo: comment out `M.fresh_model_lists()` in
  `avante.lua` `M.config` and/or `list_models = M.avante_models` in `local_ai.lua` (both have NOTE comments).

## 8zc. Update 2026-12-06

- lazy: avante.nvim c20875d→863b839 (#3472 sidebar keeps the shown chat on re-render; #3473 AtomCode added to default
  ACP providers — our `acp_providers` are unaffected), copilot.lua 3ff6dea→6b47f91 (Copilot LSP bump), neogit
  ebbfc87→08e2f8f (read-only git config lookups hidden), nvim-treesitter d3b7292→5cd21b8 (parser bumps). barbar stays
  on the fork commit 3aa77e1. No config change; Avante `make` rebuilt all six `lua/*.so` from source.
- Pinned majors vs newest tags/branches (`git ls-remote`): blink.cmp v1.10.2, codecompanion v20.5.0 (installed),
  nvim-window-picker v2.4.0, smart-splits v3.0.0, LuaSnip v2.5.0, toggleterm v2.13.1, neo-tree v3.x, harpoon2 — no new major.
- Tools: black 26.10.1→26.12.0 (ours, `operations.update`), Mason tombi v1.11.3→v1.11.4. Current: Neovim 0.12.7
  (bob 4.3.0), kulala-core 3.2.1 (= kulala.nvim `BACKEND_VERSION`), codex 0.174.0, claude 2.1.337, claude-agent-acp
  0.115.0, codex-acp 2.13.0 (@agentclientprotocol), tree-sitter 0.27.2, kulala-fmt 4.8.2 (@dont-be-evil-company),
  kulala-ls 1.11.1.
- `.github/config-test/run.lua`: the parser check did `ipairs(parsers)`, but `parsers` is `"all"` without
  NVIM_TS_PARSERS → crash on a normal machine; now falls back to `require("nvim-treesitter").get_installed()`.
- Don't run plain `:TSUpdate` for tests: it prints "Parser not available for language kulala_http" (the config's
  build uses `update(managed)` to avoid it).
- Mac: config test ALL PASSED; one warning = lazy health "found existing packages at site/pack/core" (an empty
  `opt` folder from vim.pack, Oct 11; harmless, left alone).

## 8zd. Neovim 0.13.0 (2026-12-09)

- Read `news.txt` + `deprecated.txt` of 0.13.0; grepped the config and all plugins for removed/renamed items. Nothing
  in use breaks. nvim-dbee (`cond = false`) still creates a `BufModifiedSet` autocmd (event removed in 0.13) → expect
  an error if it is re-enabled before upstream fixes it.
- Multicursor: the default clear key `<C-L>` is smart-splits here → `<Esc>` (configs/mappings.lua) runs `:noh` and
  clears the `nvim.multicursor` namespace (the documented way); old line commented out. `al`/`il` stay ours
  (treesitter-textobjects loops) over the new built-in `v_al`/`v_il` (whole buffer / line).
- Deprecated calls replaced, with the old call kept for 0.12 (`has("nvim-0.13")`): `vim.uri_to_fname` →
  `vim.uri.to_fname` (avante/file_reference.lua), `nvim_win_set_width` → `nvim_win_resize(win, width, -1)`
  (neo-tree/keep-layout.lua). Still deprecated inside plugins (removal in 0.15): plenary `vim.F.if_nil`, lazydev and
  copilot.lua `vim.uri_from_*`. Check them on updates.
- New built-in folder browser (runtime/plugin/dir.lua): neo-tree still takes `nvim .` and `:edit dir/`.
- `stdpath("log")` is now `stdpath("state")/logs`. On Windows the trust store (`:trust`) resets once.
- lazy: gitsigns c932f60, nvim-treesitter a7250f6, conform a4938f6, nvim-web-devicons ff24e6b, trouble 2013559, neogit
  0c367e5, avante ca06d15 (#3456 ACP inline edit), oil a4f13be. New opt-in options, not set: neogit
  `exit_if_last_buf`, `treesitter.determine_parser`.
- Tests (Mac): config test ALL PASSED, 0 warnings; tmux screen captures 0.12.7 vs 0.13.0 the same for a file, `nvim .`
  and `:edit dir/`; neo-tree proportional widths identical on both; `Esc`, `gQ` and cursor edits checked with the real config.

## 8ze. Restructuring, tests, load events (2026-12-14)

Backup before any change: `~/nvim-backups/2026-12-14-before-restructure/` (config tarball incl. `.git`, ignored and
untracked files; `git-status.txt`, `git-head.txt`, `uncommitted.patch`). Work was done in a copy
(`~/nvim-restructure/nvim`, original copy in `…/orig/nvim`) and copied back when finished.

Ownership (git history + the 2026-10-11 pre-AI backup): the owner wrote `configs/*`, every `plugins/<name>/init.lua` +
`<name>.lua` pair and the structure. AI-written: `lua/alexander/tools/`, `plugins/ai/local_ai*`,
`neo-tree/keep-layout.lua`, `avante/build-windows.ps1`, `.github/`, the docs; "probably AI" per the owner:
`avante/file_reference.lua` and the May AI code inside `avante.lua`/`codecompanion.lua`. AI code inside the owner's
plugin files stays where it is (owner's style), but is tested.

- **local AI** (`plugins/ai/local_ai.lua`, 793 lines, 5 jobs) → `plugins/ai/local_ai/`: `servers.lua` (kinds, ports,
  `url`, `notify`), `hosts.lua` (local-ai.json, host choice in `stdpath("state")/local-ai-host.json`, session keys;
  `generation` counter instead of clearing models' cache directly → no require cycle), `models.lua` (`get_json` = the
  only network access, cache, `resolve`, `pin/pinned/chosen`, `where`, `unavailable_message`), `avante.lua`,
  `codecompanion.lua`, `menu.lua`. `init.lua` exports only what other files use (`avante_providers`, `hook_avante`,
  `codecompanion_adapter`, `pick`, `command`, `complete`); the path `alexander.plugins.ai.local_ai` is unchanged, so no
  owner file changed. lazy imports only `plugins/*` top level, so the nested folder is never taken for a spec. The
  loaded-model check in `fetch_models` now uses the same `is_loaded` as the plain list (also accepts
  `status.value == "loaded"`; no server sends that together with the other flags differently). `:LocalAI` stays
  registered in `configs/mappings.lua`.
- **Shared JSON helper** `lua/alexander/util/json.lua` (`read` → table or nil, `write`); `tools/util.lua` re-exports
  it as `read_json`/`write_json`; `local_ai/hosts.lua` uses it (choice file write wrapped in pcall, as the old
  `io.open` check).
- **Tool installer:** `:ToolsInstall` (no names, or empty `fargs`) = our copy of every tool not ours yet;
  `:ToolsInstallMissing` = only tools found nowhere (`operations.install(nil, true)`); `:ToolsInstallAll` removed
  (commented out); `:Tools` keys `I` all / `M` missing (`A` removed). `status.copies(st)` builds the "ours / Mason /
  system" text for both the window and the health check (was duplicated). Health warns when a listed tool's active
  copy isn't ours (`:ToolsInstall <name>`). `util.swap_in(new, dir)`: rename current → `<dir>.old`, new → dir, delete
  `.old`; on failure the old copy stays (Windows can't rename a folder while a program in it runs) and the error is
  returned. GitHub installs use it (before: `delete(dir)` + unchecked `fs_rename` — on Windows a running tool left the
  receipt saying "new version"); npm now installs into `<dir>.new` and swaps (relative `.bin` links survive the move).
  PyPI: uv keeps the working copy when an update fails before replacing it (checked offline: unknown version, no
  matching Python), so no change. `pypi.installed_version` matches `<pkg> v…` at the start of a line only.
  `config-test/run.lua` installs tools only when `CI=true`.
- **file_reference.lua:** `M.is_absolute` (`/x`, `C:\x`, `C:/x`, `\\server\share`); before, Windows absolute paths
  were joined onto the current folder.
- **Load events** (owner's files, old line kept as a comment): gitsigns, indent-blankline, nvim-ufo, vim-illuminate,
  todo-comments `BufEnter` → `{ "BufReadPost", "BufNewFile" }`; auto-session `session_lens.load_on_setup = false`
  (its setup did `require("telescope")` at startup → telescope + frecency, fzf-native, ui-select, nvim-dap, trouble).
  Not changed, with reasons: window-picker `VeryLazy` (its README), kulala `SessionLoadPost` (its docs), trouble
  `LspAttach` (lualine symbols), neo-tree `VeryLazy` + init (folder takeover, 8n), Comment/ts-comments/surround/
  noice/which-key `VeryLazy` (their docs), focus `WinEnter`, lazy=false plugins (their docs). gitsigns still loads
  at start as barbar's dependency (barbar README). Telescope's dependencies nvim-dap/trouble: owner's spec, noted in
  STATUS.md. Measured in a real pty, median of 7 (Mac, M2 Max): start screen 103.1 → 74.2 ms (34 → 23 plugins),
  `nvim file.lua` 172.3 → 150.8 ms (45 → 40), `nvim .` 121.2 → 90.3 ms (35 → 24). Same results before/after for a file
  given at start, opened later and restored by a session (gitsigns, ibl extmarks, ufo attached + foldlevel 99,
  illuminate, todo-comments extmarks).
- **Formatting:** conform `markdown`, `yaml` → prettier (the existing `formatters/prettier.lua` already had their
  parsers); `.prettierrc.json` (`printWidth` 120), `.prettierignore` (`lazy-lock.json`). Formatted: all Lua (stylua;
  only line wrapping changed, e.g. one key in gitsigns.lua), Markdown/JSON/YAML (prettier: table alignment, `*em*` →
  `_em_`; word content checked identical), TOML (tombi: typos.toml), kulala-demo.http (kulala-fmt: titles → request
  names, long query split over lines; 8 requests unchanged), `build-windows.ps1` (PSScriptAnalyzer, see PowerShell
  below). Not formatted: `lazy-lock.json` (lazy's own format), `.gitignore`.
- **PowerShell** (owner's OK, 2026-12-14): installer recipes `pwsh` (PowerShell/PowerShell, 7.7.1: `powershell-{v}-osx-
arm64.tar.gz`, `…-osx-x64`, `…-linux-x64`, `…-linux-musl-x64`, `…-linux-arm64`, `PowerShell-{v}-win-x64.zip`,
  `…-win-arm64.zip`; bin `pwsh`/`pwsh.exe`) and `powershell-editor-services` (4.7.0, `PowerShellEditorServices.zip`,
  asset key `any`, `bins = {}`). Installer: `any` asset fallback in `github.asset_for`; module receipts with empty
  `bins` (no launcher); `status.status` for a module = receipt only; tools-test skips starting modules. LSP:
  `powershell_es` in `M.servers`, `lspconfig/powershell_es.lua` (`bundle_path`, `program = "pwsh"`);
  `enable_found` now accepts `config.program` for function `cmd`s (before: every function `cmd` was enabled, which
  would have errored on every `.ps1` without pwsh). Formatter: `conform/formatters/psscriptanalyzer.lua` (stdin,
  `Import-Module <bundle>/PSScriptAnalyzer; Invoke-Formatter`, UTF-8 console encodings, condition = bundle present);
  `formatters_by_ft.ps1`. Checked headless with the full config: filetype `ps1`, powershell_es attached and initialized,
  0 diagnostics on build-windows.ps1, conform output identical to the direct pwsh run; pwsh (the server) exits within
  ~1 s after Neovim quits. Also installed system-wide on the Mac with Homebrew (`powershell` formula, owner's request;
  zsh CHANGELOG 2026-12-14).
- **Tests added** (`.github/`):
  - `unit-test/run.lua`: tiny runner (`describe`/`it`/`T.*` helpers), re-executes itself sealed (HOME, XDG_*,
    LOCALAPPDATA, TMP → an empty temp folder; refuses to run if a stdpath is outside it; only lazy's plugin folder
    passed in via `NVIM_UNIT_LAZY`). `--coverage`: `debug.sethook` line hook with `jit.off()`, code lines from LuaJIT
    bytecode line info (`jit.util.funcinfo`/`funck`, nested protos). Specs: `local_ai`, `tools`, `file_reference`,
    `keep_layout`, `autocmds`, `plugin_glue` (kulala, treesitter, mason-lspconfig, avante helpers + key actions),
    fakes for servers/programs/plugins. 150 tests, 100% of lines in every COVERED file.
  - `unit-test/mutate.lua`: mutation testing ("break test"): operators `== ~=`, `and or`, `true false`, `< <=`,
    `> >=`, `+ 1 / - 1`, removed `not`, emptied strings, early `return`; keeps a `.mutate-backup` and restores it (also
    after an interrupted run). Run per file in separate copies of the config to parallelise.
  - `startup-test/run.lua`: starts the config headless over RPC (`--headless --embed`) and sends `UIEnter` after
    `VimEnter` (lazy fires VeryLazy and measures startuptime there; a Neovim can't be another Neovim's UI: "failed to
    parse redraw event"). Sealed: temp state/cache; data folder = links (junctions on Windows) to the real data
    entries except `sessions`. Checks plugins not loaded at start (file plugins, on-use plugins) and the file plugins
    on a file given/opened later/restored (session saved with `:AutoSession save`: a quit sent over RPC doesn't run
    auto-session's VimLeavePre save). Against the original config it reports the old problems.
  - `snapshot/snapshot.lua`: behaviour snapshot (plugin specs, resolved opts, keymaps, commands, options sorted,
    autocmds; `<CONFIG>`/`<STATE>` placeholders; lazy's `spec.disabled` left out — its content varies between runs;
    runtimepath sorted, `/after` dirs left out). Final diff original → new: exactly the intended changes (5 events,
    auto-session `session_lens`, `ToolsInstallAll` → `ToolsInstallMissing`).
- **Side effects found and cleaned** (before the sealing existed): a mutant (`NVIM_TOOLS_DIR or …` → `and`) made one
  test run use the real tools folder: 14 fake packages, 12 fake launchers (`a`, `b`, `tprog`, `*-bin`…), 30 log lines —
  moved to `~/nvim-backups/2026-12-14-test-leftovers/` (real tools untouched: dates unchanged). pty benchmark runs
  saved 2 sessions for the test folders in the real `stdpath("data")/sessions` (moved), added 8540 `luac` cache files
  for temp paths (moved) and filled barbar's `recently_closed` in `~/.cache/nvim/barbar.json` (test entries removed;
  the owner's earlier entries were already pushed out — not recoverable, cache only).
- Bugs found and fixed (owner's OK): `file_reference.resolve_path` accepted a folder when a buffer inside it was open
  (`bufnr()` partial match) → exact match over loaded buffers (`loaded_buffer`); `hosts.save_mode` errored when the
  state folder couldn't be created (`vim.fn.mkdir` E739) → pcall; `NVIM_TS_PARSERS` kept empty names between commas →
  trimmed, empty names dropped. Each has a test.
- **Runaway processes (incident, fixed):** after the session stopped at its usage limit, ~9 test processes ran at 100%
  CPU for over an hour until stopped from outside. Cause (reproduced): mutate.lua → `vim.system(run.lua, {timeout})`;
  run.lua re-ran itself sealed (outer → inner). `vim.system`'s timeout kills only its direct child, so when a mutant made
  a test loop forever, the outer run.lua was killed and the inner one kept looping, orphaned; every such mutant over the
  hours left one. Killing mutate.lua/job.sh at the end didn't reach them either. Fix: `.github/watchdog.lua`, used by
  every test entry point (unit-test/run.lua outer + inner, mutate.lua, startup-test, config-test, tools-test, snapshot):
  exits when the parent is gone (`os_getppid()` changed or `kill(ppid, 0)` fails — Windows keeps the old ppid) or a time
  limit passes; a 1 s uv timer (works during waits; os.exit isn't allowed in a fast event → self-SIGKILL after killing
  tracked children) plus a debug count hook (works inside endless Lua loops; `jit.off()`); tracked children are killed
  on exit. run.lua's coverage hook also calls `watchdog.check`. mutate.lua: 30 s per test run (normal runs < 1 s),
  reports "endless loop" mutants, `--all [jobs]` dispatches workers itself (copies of the config), no xargs. Verified:
  busy loop, hung `vim.wait`, tracked child (`sleep 300`), orphaned test (parent shell killed), a looping spec under a
  5 s outer timeout, and mutate.lua killed with SIGKILL mid-run → 0 Neovim processes within seconds.
  Second cause (found in the round-2 run: 2 orphans at 100% CPU, killed): the inner process's watchdog did call `stop`
  (debug log: `ppid=1` → STOP), but `os.exit(124)` from a debug hook inside a scheduled callback during `vim.wait`
  returned without exiting. `stop` now always ends the process with `uv.kill(getpid(), "sigkill")` after killing tracked
  children (exit status = signal 9). Also: tools_spec's `nvim --clean -c "lua …"` helper got `-c "cquit 4"`, because a
  failing `-c` (a mutant dropped its env) left a headless Neovim open forever (idle orphan). Re-verified: busy loop,
  hung wait, tracked child, orphan in main chunk and in a scheduled loop, the exact `operations.lua` line-18 mutant under
  the 30 s limit, and a full single-file break test of operations.lua (9 endless-loop mutants) → 0 processes left.
- Owner's requests after the review: 94 key `desc` strings capitalised (first letter only; 96 already were) in 12
  files; `illuminate/init.lua` wrapped in a list; telescope `dependencies`: `mfussenegger/nvim-dap` commented out with a
  note, new `plugins/nvim-dap/init.lua` (`lazy = true`, TODO kept); trouble stays (telescope.lua `M.config` requires
  `trouble.sources.telescope`). Checked: loading telescope loads trouble, not nvim-dap; nvim-dap still installed;
  snapshot differs only in those specs and the descriptions; unit + startup tests pass.
- **Break test, round 2** (all files, `--all 4`, ~60 min incl. ~400 runs on settings-only lines; those two files are now
  left out of `--all`): 4672 changes, 3606 caught. Not caught, by kind: wording only (messages, prompts, help texts,
  hints); settings values in `avante.lua`/`kulala.lua` (checked by the snapshot instead); no-difference changes — `return
nil` vs bare `return`/`false` where only truthiness is used, `>=` vs `>` on values that are never equal, sort
  comparator `<=` on distinct keys, `{ clear = false }` on an augroup created once, `text = false` (same strings on
  macOS), `get_runtime_file(…, true)`, `fs_stat`'s `stamp` separators, `has("nvim-0.13")` on 0.13 (both functions
  exist), Neovim clamping the cursor column, keep-layout guards that only matter for events neo-tree never sends twice.
  Endless-loop changes are counted as caught.

## 8zf. Update 2026-12-14

- Backup: `~/nvim-backups/2026-12-14-before-update/lazy-lock.json`. lazy `check` (sealed state/cache) → 15 with updates;
  barbar skipped (local `dir`). Commit subjects read for all 14 (no config impact): alpha ca92341→764cb9e (`vim.F.if_nil`
  0.13 patch), codecompanion 73404a1→bebdb35 (20.6.0: `$XDG_CONFIG_HOME/agents`, n8n adapter, ACP fixes), conform
  a4938f6→d016443, copilot.lua 6b47f91→e32af8b, fzf-lua ab9617d→eabc396, gitsigns c932f60→27dbb8d (`compat!`: drops 0.11),
  kulala 6962e6f→74770c9, neogit 0c367e5→d2e984a, nvim-dap cfa2d58→844fb68, nvim-lint 6bf29b9→232133d, nvim-lspconfig
  06aa01d→be6090f (taplo deprecated for tombi — already tombi), nvim-treesitter a7250f6→194492a, nvim-web-devicons
  ff24e6b→f7a6f12, oil a4f13be→4111fbe (nvim.dir handling). Pinned majors: blink.cmp 1.10.2 (no 2.0), codecompanion
  20.6.0, smart-splits 3.0.0, LuaSnip 2.5.0, window-picker 2.4.0, toggleterm 2.13.1, neo-tree 3.42.0 (branches v1–v3 only),
  harpoon2 branch.
- Tools via `operations.update`: prettier 3.10.3, lua-language-server 3.19.4, stylua v2.7.0, deno v2.9.9, hadolint
  v2.16.1, rust-analyzer 2026-12-14, typos-lsp v0.1.59, tombi v1.12.0. Release assets re-checked for every GitHub recipe:
  new `win_arm64` for deno (`deno-aarch64-pc-windows-msvc.zip`) and stylua (`stylua-windows-aarch64.zip`); hadolint,
  lua-language-server, circom-lsp still have no Windows ARM build. stylua 2.7 reformatting needed two passes on
  barbar/init.lua (stable afterwards, checked 4×).
- Mason (registry refresh, `pkg:install` for outdated): black 26.12.0, deno v2.9.9, hadolint v2.16.1, prettier 3.10.2,
  rust-analyzer 2026-12-07, tombi v1.12.0, typos-lsp v0.1.59 (Mason's registry lags: stylua 2.6, lua-language-server
  3.19.2 still listed as newest there).
- Parsers: `nvim-treesitter.lua` `M.build` (install all + update managed) → go, swift, scala, erlang, perl, vhdl rebuilt.
- Kulala core: `backend.ensure_installed` 3.2.1 → 3.2.4 (saved license reused).
- Outside programs: `brew upgrade fzf` (0.76.0), `npm i -g @agentclientprotocol/codex-acp@latest` (2.15.0: quota
  labels, fixes). Current already: Neovim 0.13.0, Rust 1.100.1, tree-sitter 0.27.3, codex 0.177.4, Claude Code 2.1.346,
  claude-agent-acp 0.117.1; `brew outdated` and `npm outdated -g` empty afterwards.
- lua-language-server `--check` over `lua/` (LuaJIT, nvim runtime library): 12 warnings, none real (vim.opt type
  annotations, os_uname nil, a require-name quirk); local_ai/avante.lua `models.list(...) or {}` added.
- Tests after the update: unit 154 passed (100%), startup ALL PASSED, config-test ALL PASSED / 0 warnings.

## 8zg. Owner's cleanup decisions (2026-12-14)

- neogit dependency `sindrets/diffview.nvim` (commented) → `{ "dlyongemallo/diffview-plus.nvim", version = "*" }`
  (repo renamed from dlyongemallo/diffview.nvim; module `diffview`; README installs releases; v0.40 = 8ff0bce).
  Breaking changes in its changelog only concern `file_panel.show` / `use_icons` / Neovim ≥ 0.10 — not configured here.
  Checked: neogit `check_integration("diffview")` true, `:DiffviewOpen` opens a tab.
- `cond = false` (kept installed): fzf-lua (neogit dependency entry), mcphub.nvim (codecompanion dependency entry),
  nvim-dap (own spec). Checked: not loaded after loading codecompanion/neogit/telescope.
- `plugins/LuaSnip/{init,LuaSnip}.lua`, `plugins/nvim-autopairs/{init,nvim-autopairs}.lua`, `plugins/lspkind/init.lua`
  (git mv of the modules; specs copied unchanged; snapshot: no spec/opts difference for the three).
- Removed: `plugins/nvim-cmp/` (nvim-cmp + cmp-buffer/-path/-cmdline/-nvim-lua/-nvim-lsp + cmp_luasnip), copilot-cmp
  spec + `copilot/copilot-cmp.lua`; references commented out with a note (avante + nvim-autopairs dependency entries,
  `cmp-nvim-lsp` in diagnostics/init.lua, the autopairs confirm hook, `CmpItemKindCopilot` highlight — unit test
  adjusted). Lock rewritten (`lazy.manage.lock.update`): 72 entries. Plugin folders of the 8 removed plugins and the old
  `diffview.nvim` moved to `~/nvim-backups/2026-12-14-nvim-cmp/plugin-folders/` (no `Lazy clean`).
- nvim-ufo vs native folding (owner: replace only if it fully replaces): native setup tried (fold options in
  options.lua; FileType rule: `vim.treesitter.foldexpr()` where `query.get(lang, "folds")` exists, else
  `foldmethod=indent`; ufo `cond = false`) and compared per line (`foldlevel()` of every line, 9 files). Identical for
  json, markdown, python, toml, typescript, yaml, gitignore; different for lua (22 lines: ufo keeps two folds that start
  on the same line — call arguments and the callback inside; native foldexpr can start only one fold per line) and for
  indentation folds (ufo's indent provider includes the header line, `foldmethod=indent` doesn't). → reverted, ufo kept;
  folds re-measured identical to the baseline.
- Checks: unit 154 passed (100%), startup ALL PASSED, config-test ALL PASSED / 0 warnings (67 active plugins), Insert
  mode: `foo(` → `foo()`, blink/LuaSnip (33 lua snippets)/autopairs/lspkind loaded, cmp not loaded; Copilot server
  1.579.0 starts and attaches.

## 8zh. Fixes after the Surface's Ubuntu test (2026-12-14)

- pwsh on Linux without libicu aborts at start ("Couldn't find a valid ICU package"; signal 6); conform.format still
  returned ok. Recipes can now have `env = { [os] = { NAME = "value" } }`, written into the tool's start script
  (`tools/launchers.lua`); `pwsh` sets `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1` on Linux. One place for the formatter and
  `powershell_es` (both start `tools/bin/pwsh`). Existing installs need `:ToolsInstall pwsh` once (rewrites the script).
- `tools/health.lua`: a tool used from Mason/system that has no build for this system → info instead of warning.
- `.github/watchdog.lua`: `family(pid)` (all descendants, `nvim_get_proc_children`), `kill(pids)`; they are stopped on
  `VimLeavePre` and when the watchdog stops the test. Listing processes isn't allowed in a timer callback → scheduled,
  with the next tick as fallback. The startup test also stops what its inner Neovims left behind.
- config-test: formats a `.ps1` and waits for `powershell_es` where pwsh and Editor Services are our copies.
- Checks (Mac): unit 160 passed (100%); the 3 watchdog tests fail with the old watchdog; break test: launchers 22/22,
  health: only wording and the Windows-only Visual Studio search not caught; startup ALL PASSED; config-test ALL PASSED /
  0 warnings, also with `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`. Surface Ubuntu without libicu (its Claude session): pwsh 7.7.1 starts with the variable set by hand and crashes without it; the new start script itself is not tested there yet.
- `Lazy! restore` with new plugins in the lock: lazy first installs those and rewrites `lazy-lock.json` from the installed
  versions, so the others stay at their old commits. → copy the lock again and restore a second time (AGENTS.md).

## 8zi. Fixes after the Surface's Windows test (2026-12-14)

- Unit tests on Windows (4 failures, all in the tests): `T.write`/`T.read` used text mode (`\n` ↔ `\r\n`: wrong sizes and
  line ends) → binary; launchers, json and the tools log write binary too. Kulala spec: `vim.fs.joinpath` turns `\` into
  `/` on Windows. tar spec: `tar_program()` is `System32\tar.exe` there → the test sets `is_win = false`. Lines only for
  macOS/Linux (chmod) are now covered on Windows as well.
- Startup test hang: `stdpath("data")` is `<appname>-data` on Windows, so the started Neovim saw an empty data folder (no
  lazy.nvim, no plugins); the test then blocked in `rpcrequest`, which has no time limit. → right folder name; "ready" is
  a file, checked with a 60 s limit. Links (junctions) to the real data folder are removed before Neovim clears its
  temporary folder.
- `.ps1` formatting on Windows: "Invoke-Formatter: Cannot determine line endings as the text probably contain mixed line
  endings" (conform.log). conform joins lines with `\n`, so a mixed file (Neovim: fileformat=unix, some lines end in `\r`)
  reaches PSScriptAnalyzer mixed. Reproduced on the Mac → the formatter converts to one kind first; the config-test uses
  such a file.
- conform's default `timeout_ms` is 1000: `ps1 = { "psscriptanalyzer", timeout_ms = 15000 }` (Mac 0.3 s, Surface Ubuntu
  0.8 s: too close). Not the cause of the failure on Windows (that took 0.3 s).
- powershell_es stayed on Windows after Neovim's exit: Neovim ends only its direct child, the `pwsh.cmd` start script. →
  `shell` = our `pwsh.exe` on Windows. Linux/Mac: PSES sometimes ignores shutdown/exit and stdin EOF (Surface: still
  running 7 min later). Mac, quitting right after attach: 4/4 left; 1/20 with other timings. Neovim's default
  `exit_timeout = false` sends shutdown and doesn't wait → `exit_timeout` (wait, then force-stop): with 2000 0/16 left on
  the Mac, 0/5 on each Surface system; graceful stop 120–206 ms, but right after attach PSES ignores shutdown and the full
  wait passed every time (Surface) → 1000. Neovim's "Waiting 1s for LSP exit" message can show for a moment at quit.
- Avante on Windows: ACP providers with a bare `command` fail ("program not found", code -32603): Avante's ACP part
  doesn't find npm's `.cmd` shims. `M.program(name)` in avante.lua: `exepath()` on Windows (at startup), else the name.
  Tested by the Surface Claude with exepath set by hand: codex and claude-code answered; CodeCompanion's ACP adapters
  already worked there. Real chats (one question each) answered on Ubuntu (4/4) and Windows (CodeCompanion 2/2).
- `:checkhealth` runs in `vim.async` since 0.13 and sets the filetype last → config-test waits for that and checks that
  every requested section reported. Earlier "0 warnings" since 0.13 didn't include health. Mac now: 1 known warning
  (lazy: empty `site/pack/core/opt` from 2026-10-11).
- Checks (Mac): unit 162 passed (100%); Kulala spec with Windows' `joinpath` simulated: old one fails as on Windows, new
  one passes; startup ALL PASSED, with a Neovim stuck at start 5 failures after 6 minutes instead of a hang; config-test
  ALL PASSED. Not tested here: Windows itself.

## 8zj. pyright environments, conform errors (2026-12-15)

- pyright (docs, import-resolution.md): `venv` + `venvPath`, then `python.pythonPath`, then `python` on PATH; no search for
  `.venv`. Checked with pyright 1.1.414: a package only in `.venv` is unresolved, resolved with `--pythonpath`. →
  `lspconfig/pyright.lua` `before_init` sets `settings.python.pythonPath` (Neovim gives every started server its own
  copy of the config, so projects don't mix). Skipped with `VIRTUAL_ENV`/`CONDA_PREFIX`; stops below the home folder.
- The config-test makes a real environment (`uv venv --no-python-downloads`; pyright runs its Python, so an empty fake
  doesn't work) with a package only there. It fails without `pyright.lua` and passes with it.
- conform: `err.debounce_message` hides every failure after the first in a row; `quiet = true` + the callback `M.report`
  shows all of them. A formatter killed by a signal has `code = 0` in `vim.system`'s result, conform checks only `code`
  and drops the empty output with a log line: still silent (upstream; not reported).
- barbar in `lazy-lock.json` on the Surface: the Mac uses the local checkout (`dir`), which lazy never locks; the Surface
  installs from GitHub, so lazy adds a line. Same commit (pinned in the spec), harmless.
- Surface Claude: `.ps1` `<leader>fm` with real keys on Ubuntu works (4 presses, 0.6–1.0 s, nothing left running).
- Checks (Mac): unit 169 passed (100%), startup ALL PASSED, config-test ALL PASSED, 0 warnings; break test: pyright.lua
  11/12 (the other one makes no difference), conform: settings only. Not tested: Ubuntu and Windows.

## 8zk. Sync through git (2026-12-16)

- Trial clones of all 177 files on the Mac, compared by md5: `core.autocrlf=true` (Git for Windows' default) without
  `.gitattributes` 176 differ; with `* text=auto eol=lf` 0 differ; `autocrlf=false` 0 differ.
- GitHub's Windows machines no longer have `unzip` (tools-test stopped before Neovim was installed) → both workflows unpack
  Neovim with Windows' own `tar.exe`.
- Pushing changes in `lua/alexander/tools/**` starts the `tools-test` workflow on GitHub (two Windows machines).

## 8zl. Update 2026-12-27 (after the macOS reinstall)

- Mac reinstalled 2026-12-26; account renamed. Restored by the reinstall session;
  checked here: unit/startup/config-test pass; pty and tmux starts (sealed state/data) attach lua_ls, pyright, typos_lsp,
  render-markdown, treesitter; Copilot authenticated; undo files are read under the new path. Kulala core 3.2.4
  downloaded with the saved token (owner sent the demo requests). Moved to the Trash (`/usr/bin/trash`): 4 swap files of
  the old account, 153 undo files of missing files, `file_frecency.bin` (v1), 76 empty harpoon lists.
  `file_frecency_v2.bin` still lists the old paths: `:FrecencyValidate!` removes them (asks first, db_safe_mode).
- Backup: `~/nvim-backups/2026-12-27-before-update/` (lazy-lock.json, tool list). lazy `check` (sealed state/cache,
  `TERM_PROGRAM=iTerm.app`) → 20 updates, all applied by `update` (lock = the check's list; image.nvim installed at its
  locked commit). Commit subjects read for all 20. Breaking-marked ones that don't touch this config: nvim-treesitter
  `@none` removed, vim/comment/scss/csharp/… parsers and queries replaced (no own queries here), mini.icons drops
  Neovim 0.9, promise-async `Promise.any` rejects with AggregateError (nvim-ufo doesn't use `any`), lspconfig
  scilab_ls option, dadbod-ui `db_ui_oracle_trim`. lspconfig rust_analyzer runs rustc with `RUSTUP_AUTO_INSTALL=0`.
- Avante cb3b84f (history/render.lua) writes thinking as `> [!THOUGHT]` (was a "🤔 Thought content:" heading) and
  offers `require("avante.config").render_markdown_avante_config()`. Its `file_types` entry `markdown.Avante` isn't
  needed: render-markdown (980585a, core/manager.lua) also matches each part of a dotted filetype, so `Avante` matches.
  Its callout is copied into `ai/init.lua` (a `require` there would load Avante with every Markdown file). Checked:
  a `> [!THOUGHT]` buffer gets the "Thought content" virtual text; Avante stays unloaded.
- Snapshot before/after: the callout, and `lazydev | LspDetach` gone (lazydev 0583847 registers LspAttach only).
- Pinned majors (`git ls-remote --tags`): blink.cmp v1.10.2, codecompanion v20.7.0, smart-splits v3.0.0, LuaSnip v2.5.0,
  window-picker v2.4.0, toggleterm v2.13.1, neo-tree 3.42.0 (v3.x branch; no v4) — no new majors.
- Tools: `operations.update` → "All our tools are up to date"; Mason: no packages installed. `brew outdated` lists only
  bottom (not used by Neovim). Parsers: 323 available, 0 missing; 66 rebuilt by the build step.
- cond=false plugins (colorful-winsep, fzf-lua, mcphub, nvim-dap, nvim-dbee) aren't installed on a fresh machine (lazy
  skips them) and keep their lock entries; lazy doesn't update them.
- Checks: unit 169 passed (100%), startup ALL PASSED, config-test ALL PASSED, 0 warnings; stylua check ok.

## 9. Prompt for the next AI

> Read AGENTS.md first (the rules), then STATUS.md (current state, what is pending). The prompt below is from the original migration and is partly outdated.

> Continue from this completed migration in /Users/alexandrmartirosyan/.config/nvim. Read CHANGELOG.md, MIGRATION_NOTES.md, and git status first. Preserve pre-existing/uncommitted edits and the branch codex/nvim-plugin-upgrade. Do not merge files, rearrange folders, remove plugin/dependency declarations or the user's comments/commented-out code, modify the separate local Barbar repo without being asked, or run Lazy clean. Disabled plugins stay declared. Do not redo all 72 plugin checks or rerun passed tests without a relevant change. The installed plugin upgrades and API repairs are complete, Neovim runs 0.12.6 through bob, and all Treesitter parsers are installed; Kulala Core 1.3.1 is activated, local HTTP requests and kulala-fmt formatting are verified. Never write tokens into the repository/chat. Remaining: visually confirm Kulala/lualine response tabs in a real UI; repair only a demonstrated failure and update both documents immediately. AI auth/real terminal image checks are manual acceptance items. Snacks, Ruff, AI consolidation, TypeScript 7, or structural redesigns require a separate user selection. Report behavioral changes and limitations, not a line-by-line edit diary.
