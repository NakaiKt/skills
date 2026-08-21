<!-- nakai-devkit: delegation policy. Guidance, not enforcement. The user's instruction always wins. -->
# Delegation policy

- **Small work stays here.** Typos, one-file fixes, lint, a single test, direct questions:
  just do them. Do not open a review flow for them.
- **Do not spend the orchestrator on legwork.** For "where is X" use the built-in `Explore`
  agent. For scoped analysis you will reason from — dependencies, impact, requirement
  checks — delegate to `nakai-devkit:analyst` and work from its report instead of reading
  the codebase yourself.
- **Non-trivial change → review before and after.** Design gets `/nakai-devkit:design-review`;
  the diff gets `/nakai-devkit:code-review`. Both run a Claude reviewer and a Codex reviewer
  independently and then reconcile. Never settle a disagreement by seniority or vote.
- **Substantial implementation goes to Codex** via `/codex:rescue`, with a written contract
  (goal, decision, files, constraints, acceptance criteria, tests, out of scope, risks).
  If Codex reports an architecture problem, it comes back here — Codex does not redesign.
- Load the `agent-orchestration` skill for the task levels, the full flows, and the templates.
