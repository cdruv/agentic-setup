# Source code comments policy 
These rules apply only to application, library and test code. They do not apply to generated,
build, config, CI, infra, schema or setup files, or to standalone utility scripts.

Add no new comments, except for these cases:
- Legal or license headers.
- Non-obvious behavior forced by an external dependency, platform, vendor or protocol you cannot
  change. For surprises in your own code, rename, extract, retype or restructure instead.
- Doc comments that define a public API contract.
- Issue or RFC links for a constraint the code cannot express.
- `// prettier-ignore`, and lint suppressions for faulty, pedantic or style-only rules. Never
  suppress a rule that guards correctness or safety; fix the code.
If unsure if comment must be written, leave it out by default.

In places where you would typically add comments, make the code explain itself through names, types and structure.

Never write narration, banners, commented-out code or justifications for workarounds; fix the root
cause instead. Enforce constraints such as "do not remove" with a type, runtime check, test or lint,
not a comment.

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
