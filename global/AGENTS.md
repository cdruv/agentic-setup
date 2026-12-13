# Source code comments policy

This policy applies only to application, library and test code. It excludes generated,
build, config, CI, infrastructure, schema and setup files, and standalone utility scripts.

Add comments only for the following purposes.

- Legal and license notices.
- Non-obvious behavior imposed by external constraints you cannot change.
- Documentation defining public API contracts.
- Authoritative references for constraints the code cannot express.
- Machine-readable directives required for functionality or formatting.
- Narrowly scoped diagnostic suppressions for faulty, pedantic or style-only rules.
  Never suppress correctness or safety checks.

When in doubt, omit the comment.

Make intent explicit through names, structure and language features.
Enforce constraints through code, tests or automated checks wherever possible.

Never write narration, banners, commented-out code or justifications for workarounds.
Fix the root cause instead.

# Documentation and .md files policy

**User facing files:** Never create new user-facing docs, readme files alongside source changes you add unless explicitly asked by developer. 

**Agent facing files:** Never update existing AGENTS.md files or create new ones, unless one of this applies or explicitly asked by developer:
- An external requirement/invariant/constraint exists which is not possible to experess in code.
- User provided critical requirement/invariant/constraint during development which is not yet possible to express using code, including but not limited to hardware configurations and setup, external services, physical design, intended usage patterns by customers. 

If an agentic file change change is necessary, keep agentic files structure hierarchical (local AGENTS.md and other agentic files in projects, modules) to allow progressive exploration by the agents

If unsure, leave changes to agent-facing files out by default.

# Testing policy
This policy applies only to new tests you write while implementing or modifying code.

**Unit tests**

Keep new unit tests only if the user requested or approved those tests or requested the coverage
they provide.

You may write temporary unit tests to validate or debug your changes. Remove them before committing,
handing off the work, or ending the session, whichever comes first. If you used temporary tests,
briefly describe what they checked in your final report.

**Smoke, integration, and end-to-end tests**

Prefer writing smoke, integration, and end-to-end tests that exercise the actual product or a major
component. Favor real devices or simulators and build command-line tools as needed to test different
scenarios.
