# Avante's built-in subscription logins

Written 2026-11-12 (Avante at commit `8cc5ae8`). Avante talks to Codex and Claude through ACP agents (`codex-acp`,
`claude-agent-acp`), see `lua/alexander/plugins/ai/avante/avante.lua`.

**Status:** the **ChatGPT** login is configured (`providers.openai.auth_type = "subscription"`; run
`:Avante chatgpt login` once, then pick `openai` with `<leader>iap`). Auto-suggestions and the Claude login are
**not** enabled — the rest of this file is for that decision.

## What it is

Since Nov 2026 Avante can log in to subscriptions itself, without an ACP agent:

| Login            | Command                 | Provider setting                              | What it uses                           |
| ---------------- | ----------------------- | --------------------------------------------- | -------------------------------------- |
| Claude Pro/Max   | `:Avante claude login`  | `providers.claude.auth_type = "subscription"` | add-on `rig-claude-cloak`              |
| ChatGPT Plus/Pro | `:Avante chatgpt login` | `providers.openai.auth_type = "subscription"` | OpenAI's own sign-in (auth.openai.com) |
| GitHub Copilot   | `:Avante copilot login` | provider `copilot`                            | Copilot sign-in                        |

Credentials are stored locally (`~/.local/share/nvim/avante/claude-cloak/`, `.../avante/chatgpt/`, `.../avante/copilot/`)
and requests go straight to Anthropic / OpenAI / GitHub — not to any Avante server.

## What you would gain

- **Automatic suggestions** (grey "ghost text" while typing, accept with a key). They only work with these built-in
  providers, not with ACP agents (checked in Avante's code: `suggestion.lua` uses the normal provider request path).
  Setting: `behaviour.auto_suggestions = true` and `auto_suggestions_provider = "<provider>"`.
- Avante's own assistant drives the model: tighter fit with Avante's UI (its diff view, `:AvanteModels` model
  picker), no separate Node.js process.

## What you would lose (compared with the ACP agents you use now)

- With `claude-agent-acp` / `codex-acp` the real Claude Code / Codex agent does the work: their own tools and prompts,
  your `CLAUDE.md` / `AGENTS.md` rules, sessions, permission modes; the same agents also work in CodeCompanion.
  The built-in providers use Avante's assistant instead — not necessarily better or worse, just different.

## Things to know before turning it on

- **Cost in plan limits:** suggestions send a request every time you pause typing (Avante's default: 600 ms).
  That uses up a Pro plan's limits fast. Avante's README calls auto-suggestions "a high-frequency operation and
  therefore expensive" and warns against using the `copilot` provider for them (avante.nvim issue #1048).
  You already get ghost-text suggestions from copilot.lua.
- **Claude login risk (your decision):** the add-on is named "cloak" because it presents itself to Anthropic as
  Claude Code (a `claude-cli/…` user agent and Claude Code billing header). Anthropic's Usage Policy prohibits
  services that "misrepresent the product or client being used" and routing requests through consumer
  subscriptions; its terms allow warning, throttling, suspending or terminating access. In 2026 Anthropic blocked
  third-party tools that used subscription logins (OpenClaw, OpenCode and others) on its servers, regardless of how
  popular they were. The most likely outcome is that the login simply stops working one day; account action is
  possible but not certain.
- **ChatGPT login:** OpenAI officially allows "Sign in with ChatGPT" in third-party tools, so this one is the low-risk
  way to try Avante's own provider and suggestions with a subscription.
- Untested in this config.

## How it could be enabled (example, untested)

```lua
-- lua/alexander/plugins/ai/avante/avante.lua, inside M.opts
providers = {
	openai = { auth_type = "subscription" }, -- already configured; run :Avante chatgpt login once
	-- claude = { auth_type = "subscription" }, -- then :Avante claude login (see the risk above)
},
auto_suggestions_provider = "openai",
suggestion = { debounce = 1000, throttle = 1000 }, -- fewer requests than the 600 ms default
behaviour = {
	-- ...existing settings...
	auto_suggestions = true,
},
```

The ACP providers (`codex`, `claude-code`) can stay for the chat; switch with `<leader>iap`.
If copilot.lua's own suggestions stay on too, both would show ghost text — one of them should be turned off.

Sources: Anthropic Usage Policy https://www.anthropic.com/aup · Anthropic support "Use the Claude Agent SDK with your
Claude plan" https://support.claude.com/en/articles/15036540 · The Register, 2026-02-20
https://www.theregister.com/2026/02/20/anthropic_clarifies_ban_third_party_claude_access · The New Stack, "Sign in with
ChatGPT" https://thenewstack.io/sign-in-with-chatgpt/ · Avante's `lua/avante/providers/claude.lua`, `openai.lua`, README.
