# agentic-setup

This repo holds skills and subagents, and `install.sh` links them into the harnesses listed in
`harnesses.conf`.

- Before adding, adopting or changing any skill, subagent or harness, read
  `docs/adapting-skills.md` and follow it exactly. Its MUST/NEVER rules are not optional.
- Install Codex subagent TOMLs as hard links and verify each agent launches, because Codex can
  list symlinked agents but refuses to spawn them.
- Never edit `.agents/skills/`; `npx skills` owns it.
- After any change, run `./install.sh --check` and fix everything it reports.
- `VERSION` is major.minor.patch. Minor means agents see a change (skills, subagents, global rules,
  harnesses); patch means tooling only. `versioning.conf`, the pre-commit hook and `install.sh`
  enforce the minimum bump but cannot detect a major change: bump major instead when a change
  reworks the architecture or overall functionality, such as the install layout, how harnesses are
  wired, or the versioning scheme.
