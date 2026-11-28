---
name: no-comments
description: "Spawn the comment-sicko subagent on a diff, fix the findings you accept, and offer encodings for claimed constraints."
disable-model-invocation: true
license: MIT
metadata:
  upstream: https://github.com/cursor/plugins/tree/b7b93c36be9bcc36a74db438e0fd385d660bc559/pstack/skills/no-comments
  upstream-commit: b7b93c36be9bcc36a74db438e0fd385d660bc559
---

# No comments

Spawn the `comment-sicko` subagent. Act on the findings you accept.

Defer to the subagent's fresh perspective.

## Harness

Where a step differs by harness, it lists one line per harness. Follow only the line for the harness you are running in. Never pass a field the tool schema rejects.

**Spawn `comment-sicko`.** Pass the scope (files or diff range, base branch, absolute working directory). Do not override model or effort; the agent file sets them.
- **claude-code:** `Agent` with `subagent_type: "comment-sicko"`, `description: "Comment Sicko pass"`, the scope as `prompt`. The result is its report; if it runs in the background, wait for the completion notification.
- **cursor:** `Task` with `subagent_type: "comment-sicko"`, the scope as the prompt. Do not pass `readonly: true` or `run_in_background`. The result is its report.
- **codex:** `spawn_agent` with `task_name: "comment_sicko"`, `fork_turns: "none"`, the scope as `message`, plus `agent_type: "comment-sicko"` if the schema offers it. Then `wait_agent` with `timeout_ms: 600000` until its final answer arrives; repeat on timeout.
- **antigravity:** `invoke_subagent` with `TypeName: "comment-sicko"`, `Role: "Comment Sicko"`, `Workspace: "inherit"`, the scope as `Prompt`. Its report arrives as a message when it finishes; wait for it.

**If `comment-sicko` is not available,** spawn a general agent the same way and start its brief with "Read this file, skip any frontmatter, and act as that persona:" and the path.
- **claude-code:** `subagent_type: "general-purpose"`, path `~/.claude/agents/comment-sicko.md`.
- **cursor:** `subagent_type: "generalPurpose"`, path `~/.cursor/agents/comment-sicko.md`. The Cursor CLI ignores home-folder subagents, so this is the normal path there.
- **codex:** no `agent_type`, add `reasoning_effort: "high"`, path `~/.codex/agents/comment-sicko.toml` (the persona is its `developer_instructions`).
- **antigravity:** `TypeName: "self"`, path `~/.gemini/config/agents/comment-sicko.md`.

**Ask the user.**
- **claude-code:** `AskUserQuestion`; in `claude -p` it is absent, so ask in plain text and end the turn.
- **cursor:** `AskQuestion`; where it is absent, ask in plain text and end the turn.
- **codex:** `request_user_input` if it is listed this turn; otherwise ask in plain text and end the turn.
- **antigravity:** `ask_question` with `questions: [{question, options, is_multi_select}]` (at least 2 options, no "Other"); in `agy -p` questions are skipped, so ask in plain text and end the turn.

## Scope

Use the files or diff the user gave. Otherwise use the current diff against the base branch, default `main`, including the working tree.

## Steps

1. Spawn `comment-sicko` with the scope and wait for its report. Do not restate its rules.
2. Inspect its report and diff. Reject application-code edits, scope escapes, deletions that a listed exception protects, misstated `MUST KILL` reasons, and flags that treat kept intentional code as guilty. Reshape flags on surprises in our own code stay actionable. Do not restore those comments. A keep survives only with proof it is about something we cannot change. Audit lint and TypeScript suppressions in scope that it missed. Correctness or safety suppressions stay actionable `MUST KILL`s. Restore deletions only with an exact exception and proof inside the scope. Before accepting a thin `IMPORTANT` or `do not remove` kill or keep, trace its symbol or dig up its history: read `git log -L` and `git blame` for the lines, then the commits and PR threads that introduced them. Cite what the authors wrote and mark your own inferences as inferences. If a kill is ambiguous, do not restore. If a keep is refuted or still ambiguous, delete it. Revert the rejected report's changes with `git restore <paths>` and rerun once: spawn a fresh `comment-sicko` (in codex, a new `task_name` such as `comment_sicko_2`) with the failure named, never a follow-up to the old one. Reject a second bad report, report it as open, and fail the run.
3. Fix trivial accepted flags directly by deleting a dead path, dropping a parameter, or using the real API. If any fix needs a new shape, sketch it once for the whole accepted set and the surrounding code: draw two candidate shapes (types, signatures, module boundaries) and pick the one where each piece of state has exactly one owner and callers need to know the least. Stop at the sketch. Step 4 implements it.
4. Implement the smallest root-cause fix in scope. Remove every named workaround. If the root cause is out of scope, land the smallest in-scope fix and report the rest as open. Fix root causes, never add symptom guards, and never widen the scope or fix instances outside it.
5. Constraint comments say `do not remove`, `do not change wording`, or `talk to X before changing`. Leave keeps about things we cannot change. For the rest, offer the cheapest in-scope type, runtime check, test, or CI lint that enforces the constraint, and ask the user for approval. An unattended or eval run needs approval given up front. If approved, encode the constraint, then delete the comment. Otherwise delete it, report the constraint as open, and sketch the out-of-scope work.
6. Report the deletion count, restored comments, reruns, the shape sketch, fixes, encoding offers, encodings, unenforced constraints, and other open work.
