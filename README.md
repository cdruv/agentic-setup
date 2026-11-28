# agentic-setup

Skills and subagents for **Claude Code**, **Cursor** and **Codex**, kept in one repo and linked
into each harness.

## Usage

```sh
./install.sh          # create or repair links (safe to re-run)
./install.sh --check  # report problems, change nothing
```

## Layout

```
harnesses.conf                 the supported harnesses (the only list install.sh uses)
skills/<name>/                 own and adopted skills
  SKILL.md                     one copy for every harness; per-harness lines inline
  subagents/<agent>/<id>.<ext> per-harness subagent file
.agents/skills/                external skills managed by `npx skills` (do not edit)
docs/adapting-skills.md        the rules for writing and adapting skills
claude/statusline.sh           Claude Code status line
```

To add or adapt a skill, or add a harness, follow [docs/adapting-skills.md](docs/adapting-skills.md).

## What install.sh does

1. **Reads `harnesses.conf`.** Each line gives a harness id, the skills folder to link into, the
   subagents folder, the subagent file extension, and other skill folders the harness reads.
   Set `HARNESSES_CONF=<path>` to use another file.
2. **Finds skills:** every folder with a `SKILL.md` in `skills/` (own) and `.agents/skills/`
   (external). The same name in both is an error.
3. **Links each skill** into every distinct `skills_dir`: today `~/.claude/skills` (Claude Code)
   and `~/.agents/skills` (Cursor and Codex). Cursor also reads `~/.claude/skills`; both links
   point at the same folder, so it sees one skill.
4. **Links subagents:** each `skills/<skill>/subagents/<agent>/<id>.<ext>` goes to that harness's
   agents folder as `<agent>.<ext>`: `~/.claude/agents/*.md`, `~/.cursor/agents/*.md`,
   `~/.codex/agents/*.toml`. Two skills defining the same agent is an error.
5. **Links Claude files** when `claude-code` is configured: `claude/statusline.sh` to
   `~/.claude/statusline.sh`.
6. **Handles what's already there:** if a path with the same name exists and isn't a link to
   the repo, it is moved to `~/.agents/backup-<timestamp>/`, never deleted. Everything else in
   those directories is left alone.
7. **Cleans up** links to skills and subagents that were deleted from the repo.

Edits in the repo take effect immediately; re-running changes nothing.

`--check` changes nothing and reports:

- missing or wrong skill and subagent links;
- a `SKILL.md` whose `name:` differs from its folder;
- per-harness lines in `SKILL.md` and subagent files a configured harness still needs, and stale
  ones for harnesses no longer configured;
- anything in a harness skill or agents folder (including each line's `also_reads`) that didn't
  come from the repo, e.g. a skill installed with `npx skills add -g`. Tool-owned entries listed
  in `IGNORE` at the top of `install.sh` are skipped: `android-cli`, `synced`, `.system`.
