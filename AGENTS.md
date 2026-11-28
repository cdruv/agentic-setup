# agentic-setup

This repo holds skills and subagents, and `install.sh` links them into the harnesses listed in
`harnesses.conf`.

- Before adding, adopting or changing any skill, subagent or harness, read
  `docs/adapting-skills.md` and follow it exactly. Its MUST/NEVER rules are not optional.
- Never edit `.agents/skills/`; `npx skills` owns it.
- After any change, run `./install.sh --check` and fix everything it reports.
