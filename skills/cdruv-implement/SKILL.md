---
name: cdruv-implement
description: Orchestrator-workers workflow for medium-to-large implementation tasks, with independent review of the deliverables against user requirements.
---

# Lead implementation

Follow the user’s requirements, decisions, and scope. If an unresolved choice would materially affect the outcome or restrict development/testing process, ask the user as soon as you identify it.

Use `cdruv-worker` for all subagent assignments without overriding its model or effort. If unavailable, report the configuration issue and pause main execution until the issue is resolved with the user.

Use the supplied plan or have a fresh subagent inspect the repository and propose milestones, dependencies, and acceptance checks. Track progress in a temporary file in the repo so work can resume after compaction (never commit it). Remove that file after verified completion.

Delegate substantial implementation and research to fresh subagents. Include relevant requirements and ownership in each brief. Parallelize independent work with disjoint edits or separate worktrees if beneficial. Own integration and cleanup.

As orchestrator, you may make intermediate commits to simplify review. Keep each commit focused on one coherent change and include only work you or your workers produced for this task.

Test the integrated result. Have a fresh reviewer check the code and deliverables against the user’s requirements. Fix confirmed issues. Report any gaps if testing or independent review was blocked.
