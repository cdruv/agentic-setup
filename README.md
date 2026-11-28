# agentic-setup

## Usage

```sh
./install.sh          # create or repair links (safe to re-run)
./install.sh --check  # report problems, change nothing
```

## What install.sh does

The harnesses read this repo directly, through links in their skill directories.

1. **Finds skills:** every folder with a `SKILL.md` in `skills/` (own) and `.agents/skills/`
   (external). The same name in both is an error.
2. **Links each skill** into `~/.agents/skills` (read by Codex, Cursor, Gemini CLI, OpenCode,
   Copilot CLI, Amp) and `~/.claude/skills`, plus `~/.gemini/antigravity/skills` and
   `~/.junie/skills` if those exist.
3. **Links Claude files:** `claude/statusline.sh` to `~/.claude/statusline.sh`, and each
   `claude/agents/*.md` into `~/.claude/agents/`.
4. **Handles what's already there:** if a path with the same name exists and isn't a link to
   the repo, it is moved to `~/.agents/backup-<timestamp>/`, never deleted. Everything else in
   those directories is left alone.
5. **Cleans up** links to skills that were deleted from the repo.

Edits in the repo take effect immediately; re-running changes nothing.

`--check` reports missing links and anything in a harness skill directory that didn't come
from the repo (e.g. a skill installed with `npx skills add -g`). Tool-owned entries listed in
`IGNORE` at the top of `install.sh` are skipped: `android-cli`, `synced`, `.system`.
