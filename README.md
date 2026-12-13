# agentic-setup

My take on an agentic coding setup: one repo for skills, subagents, global instructions, and CLI status lines, installed as a versioned, read-only release and symlinked into every agent harness I use.

## What it covers

- **Multi-harness sync** ([`harnesses.conf`](harnesses.conf), [`install.sh`](install.sh)) — links everything into **Claude Code**, **Cursor**, **Codex** (desktop app), and **Antigravity CLI**, with `--check` to catch drift and automatic backups instead of overwrites.
- **Skills & subagents** ([`skills/`](skills/), `.agents/skills/`) — one copy per skill with inline per-harness differences (`explain-diff-html`, `no-comments` with its `comment-sicko` subagent), alongside external skills managed by `npx skills`.
- **Global instructions** ([`global/AGENTS.md`](global/AGENTS.md)) — shared policies on source comments and docs, linked to each harness's global rules file (pasted manually into Cursor User Rules).
- **Status lines** ([`claude/statusline.sh`](claude/statusline.sh), [`antigravity/statusline.sh`](antigravity/statusline.sh)) — model, effort, git status, context window, and usage limits for Claude Code and Antigravity CLI.
- **Authoring guide** ([`docs/adapting-skills.md`](docs/adapting-skills.md)) — rules for writing, adopting, and verifying cross-harness skills and subagents.

## Usage

```sh
./install.sh          # install the committed VERSION and link it into every harness (safe to re-run)
./install.sh --check  # verify links, harness coverage and VERSION bumps without changing anything
```
