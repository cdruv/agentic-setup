# Adapting skills and subagents

Rules for every skill in `skills/`. The supported harnesses are the ids in
[`harnesses.conf`](../harnesses.conf). `./install.sh --check` enforces what it can; the rest is on you.

`codex` targets the ChatGPT desktop app. `antigravity` targets the Antigravity CLI (`agy`).

## Layout

```
skills/<name>/
  SKILL.md                        one copy for every harness
  subagents/<agent>/<id>.<ext>    one file per configured harness -> <agents_dir>/<agent>.<ext>
  agents/openai.yaml              explicit-only skills: Codex's policy file (name fixed by Codex)
  LICENSE                         upstream license, when adopted
```

## Rules

1. **One copy per skill name.** Never make per-harness copies of `SKILL.md`. Cursor reads
   `~/.claude/skills`, `~/.agents/skills`, `~/.codex/skills` and `~/.cursor/skills`, and `agy` reads
   `~/.agents/skills` plus three `~/.gemini` folders, so every copy would show up as a duplicate.
2. **Keep instructions harness-neutral.** Name the subagent and describe its assignment. Let the
   harness handle invocation. If a required agent is unavailable, report the configuration issue.
   Omit tool signatures, parameter lists and fallback agents.
3. **Frontmatter** uses only keys all harnesses accept: `name` (equals the folder; lowercase, digits,
   hyphens; ≤ 64), `description` (≤ 1024), `disable-model-invocation`, `license`, `metadata`.
4. **Explicit-only skills** set `disable-model-invocation: true` (Claude Code, Cursor, Antigravity) and ship
   `agents/openai.yaml` with `policy.allow_implicit_invocation: false` (Codex ignores the frontmatter key).
5. **Sourcing.** Never edit `.agents/skills/` (`npx skills` owns it). To adopt a skill, copy it to
   `skills/<name>/`, keep its `LICENSE`, and pin `metadata.upstream` (URL at the commit) and
   `metadata.upstream-commit`. Fold dependency skills in as one or two sentences of what they make the
   agent do; never reference another skill by name.
6. **Subagents** live in the skill that uses them; two skills never define the same agent. The persona
   body is identical in every harness's file; diff the bodies before committing.

| | `claude-code.md` | `cursor.md` | `codex.toml` | `antigravity.md` |
| --- | --- | --- | --- | --- |
| Installed at | `~/.claude/agents/` | `~/.cursor/agents/` (wins over `~/.claude/agents`) | `~/.codex/agents/` | `~/.gemini/config/agents/` |
| Required | `name`, `description` | `name`, `description` | `name`, `description`, `developer_instructions` | `name`, `description` |
| Useful | `tools`, `model` (`opus`/`sonnet`/`haiku`/`fable`/`inherit`), `effort` | `model` (`inherit` or id), `readonly`, `is_background` | `model`, `model_reasoning_effort`, any other `config.toml` key | `model` (`inherit`/`flash`/`pro`), `mainAgent`, `subagent`, `commandExecutionPolicy` |
| Persona | body | body | `developer_instructions = """…"""`, no backslashes or `"""` inside | body |

`name` equals the `<agent>` folder. Codex rejects unknown keys; never add `sandbox_mode` or
`mcp_servers` there (no effect). Set Cursor's `readonly: false` explicitly when the agent edits files.
The Cursor CLI ignores home-folder subagents.
Antigravity has no `effort` key. Its default `tools` are read-only (file reads and messaging), so list
`tools` when the agent edits files or runs commands, e.g. `[read_file, edit_file, run_command]`; take names
from a `self` subagent transcript, because a wrong tool name can hang the subagent. Set `mainAgent: false` on spawn-only personas; `agy agents` then omits them, which
is expected (it lists only main agents).

## Global instructions

`global/AGENTS.md` is the one copy of the global instructions; `install.sh` links it to each
harness's `rules_file` column. Keep it harness-neutral and never add per-harness copies.
Antigravity reads
`~/.gemini/GEMINI.md`, `~/.gemini/AGENTS.md` and their `~/.gemini/config/` twins together, so a
second copy is loaded twice. Cursor has no global file (User Rules live in its settings), so its
`rules_file` is `-`.

## Adding a harness

Add a row to `harnesses.conf` and run `./install.sh --check`. Use the harness’s official docs to
supply missing subagent files. The check also flags incomplete harness lists in older skills.
When removing a harness, delete its row and remove stale entries reported by the check.

## Verifying

1. `bash -n install.sh`; then, in a scratch clone with the change committed, `HOME=<scratch> ./install.sh`,
   `--check`, and a second run that changes nothing.
2. `./install.sh --check` on the real home reports ok.
3. Run the skill on a fixture in each supported harness. For skills that delegate, confirm the
   assigned subagent ran and produced the expected result.
