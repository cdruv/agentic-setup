# agentic-setup

Skills, subagents and global agent instructions kept in one repo and linked into each harness listed in
[`harnesses.conf`](harnesses.conf).

## Usage

```sh
./install.sh          # create or repair links (safe to re-run)
./install.sh --check  # report problems, change nothing
```

## Layout

```
harnesses.conf                 the supported harnesses (the only list install.sh uses)
global/AGENTS.md               global instructions every harness adds to each project
skills/<name>/                 own and adopted skills
  SKILL.md                     one copy for every harness; per-harness lines inline
  subagents/<agent>/<id>.<ext> per-harness subagent file
.agents/skills/                external skills managed by `npx skills` (do not edit)
docs/adapting-skills.md        the rules for writing and adapting skills
claude/statusline.sh           Claude Code status line
antigravity/statusline.sh      Antigravity CLI status line
```

To add or adapt a skill, or add a harness, follow [docs/adapting-skills.md](docs/adapting-skills.md).

## What install.sh does

1. **Reads `harnesses.conf`.** Each line gives a harness id, the skills folder to link into, the
   subagents folder, the subagent file extension, other skill folders the harness reads, and the
   file it reads global instructions from (`-` for none).
   Set `HARNESSES_CONF=<path>` to use another file.
2. **Finds skills:** every folder with a `SKILL.md` in `skills/` (own) and `.agents/skills/`
   (external). The same name in both is an error.
3. **Links each skill** into every distinct `skills_dir`. Harnesses that share a folder get one
   link, and a harness that reads several of them still sees one skill, since every link points at
   the same folder.
4. **Links subagents:** each `skills/<skill>/subagents/<agent>/<id>.<ext>` goes to that harness's
   `agents_dir` as `<agent>.<ext>`. Two skills defining the same agent is an error.
5. **Links global instructions:** `global/AGENTS.md` goes to each harness's `rules_file`
   (`~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/AGENTS.md`). Cursor has no such file;
   copy it into Cursor Settings → Rules → User Rules by hand.
6. **Links status lines** for configured harnesses: `claude/statusline.sh` to
   `~/.claude/statusline.sh` (`claude-code`) and `antigravity/statusline.sh` to
   `~/.gemini/antigravity-cli/statusline.sh` (`antigravity`).
7. **Handles what's already there:** if a path with the same name exists and isn't a link to
   the repo, it is moved to `~/.agents/backup-<timestamp>/`, never deleted. Everything else in
   those directories is left alone.
8. **Cleans up** links to skills and subagents that were deleted from the repo.

Edits in the repo take effect immediately; re-running changes nothing.

`--check` changes nothing and reports:

- missing or wrong skill, subagent and global instructions links;
- a `SKILL.md` whose `name:` differs from its folder;
- per-harness lines in `SKILL.md` and subagent files a configured harness still needs, and stale
  ones for harnesses no longer configured;
- anything in a harness skill or agents folder (including each line's `also_reads`) that didn't
  come from the repo, e.g. a skill installed with `npx skills add -g`. Tool-owned entries listed
  in `IGNORE` at the top of `install.sh` are skipped: `android-cli`, `synced`, `.system`.
