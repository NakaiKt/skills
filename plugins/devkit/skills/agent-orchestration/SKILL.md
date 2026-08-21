---
name: agent-orchestration
description: How to route a task across Opus, Sonnet subagents and Codex — task levels, the design/code/final review flows, the implementation contract handed to Codex, the reviewer-disagreement procedure, and the output contracts that keep the orchestrator's context small. Use when planning a non-trivial change, deciding whether to delegate, writing a task for Codex, or reconciling two reviews.
---

# Agent orchestration

Three roles, deliberately few:

| Role | Who | For |
|---|---|---|
| Orchestrator | this session (Opus) | understanding the request, decomposition, architecture decisions, trade-offs, resolving disagreement, final judgement |
| Analyst / Claude reviewer | `nakai-devkit:analyst`, `nakai-devkit:code-reviewer` (Sonnet), `nakai-devkit:design-reviewer` (Opus) | investigation and review inside their own context |
| Implementer / independent reviewer | Codex, via `/codex:rescue` and the `codex:codex-rescue` agent | implementation, and a second opinion from a different model family |

The point of Codex is not that it writes code. It is that it is not Claude. Two reviews from
the same family correlate; two providers do not fail the same way as often.

## Task levels

Classify explicitly, and prefer the lower level when unsure. Say which level you picked.

**Level 1 — trivial.** Typo, lint, one-line bug, a single test, a small UI tweak.
Do it yourself, or hand it straight to Codex. No analysis phase, no review flow. Adding
ceremony here is the most common way this setup wastes money.

**Level 2 — normal.** A feature, a component, an API change, ordinary refactoring.

```
orchestrator
  → analyst (scoped investigation)
  → design
  → /nakai-devkit:design-review        (Claude + Codex, independent)
  → Codex implements from a contract
  → /nakai-devkit:code-review          (Claude + Codex, independent)
  → orchestrator integrates
```

**Level 3 — complex or high risk.** Architecture change, authentication, authorization,
data model, security, data integrity, several domains at once, large refactor, breaking change.

```
orchestrator
  → analysts in parallel (one question each)
  → orchestrator writes the architecture
  → /nakai-devkit:design-review        (independent) → reconcile → approve
  → Codex implements from a contract
  → /nakai-devkit:code-review          (independent) → fixes
  → /nakai-devkit:code-review --final  (independent) → reconcile
  → orchestrator decides
```

## Keeping the orchestrator cheap

- Never read a whole codebase in this context to answer a scoping question. Use the built-in
  `Explore` agent for "where is X", and `nakai-devkit:analyst` when you need findings you
  will reason from.
- Give each analyst **one** question. Two analysts with one question each beat one analyst
  with two — their contexts stay small and they can run at the same time.
- Take the report, not the evidence. If you find yourself asking an agent to paste a file,
  you asked the wrong question.
- Every devkit agent returns a fixed set of headings. If a report arrives without them, ask
  for the contract, do not work around it.

## Design approval gate

Do not start implementing until all of these hold. For Level 1, skip this entirely.

- The design meets the stated requirement, including the parts stated only once.
- No open blocking finding.
- Reviewed by Claude, and by Codex — or the absence of a Codex review is stated out loud.
- Acceptance criteria are written down.

## Implementation contract

Codex implements a decision; it does not re-derive one. Hand it this, filled in. Write
"none" rather than dropping a heading. Keep it under about 60 lines.

```
## Goal
What is true after this change that is not true now. One or two sentences.

## Architecture decision
The decision already made, and the one-line reason.

## Relevant files
Paths, one phrase each. Include files that must NOT change, if that matters.

## Constraints
Versions, APIs that must not break, layering and style rules, performance or compatibility budgets.

## Acceptance criteria
Checkable statements. "X returns Y for Z", not "works correctly".

## Tests
What to add or update, and the command that runs them.

## Out of scope
The adjacent things not to touch. Usually the most valuable section.

## Known risks
What is likely to go wrong, and what to do about it.
```

Hand it over with `/codex:rescue` or the `codex:codex-rescue` agent. Do not call the Codex
plugin's internal scripts directly — they are not a public interface and will move.

**Escalation.** If Codex reports that the architecture decision is wrong or unimplementable,
stop. Bring back what it found, why it blocks, and what it proposes. The orchestrator decides.
Codex does not redesign on its own.

## Review independence

1. Write down what is under review, once, in a file.
2. Run the Claude review and the Codex review from that same artifact.
3. Neither reviewer's output goes into the other's input, and neither is summarized before
   both are done.
4. Reconcile only then.

Be honest about the limit: both reports land in the same orchestrator context, so this
removes anchoring *between the reviewers*, not within you. Fill in the table before forming
an opinion.

| Issue | Claude position | Codex position | Evidence | Trade-offs | Risk if wrong | Decision |
|---|---|---|---|---|---|---|

- No majority vote. No seniority. Compare evidence.
- Evidence is a file, a line, a document, or a reproduction. An assertion is not evidence.
- Agreement is not proof. Two models can be wrong the same way.
- If the evidence is thin on both sides, go and get more before deciding.
- Record the decision for findings you deliberately accept without fixing, and the reason.

Classify every finding as **blocking**, **non-blocking**, or **rejected**. Do not move past a
gate with a blocking finding open.

## What to do when Codex is missing

Run `/nakai-devkit:doctor`. If Codex genuinely is not available, continue with the Claude
review and say plainly that no independent second-provider review was obtained. A
single-provider review presented as an independent one is worse than no review, because it
buys unearned confidence.

Note the one mechanical limit: `/codex:review` and `/codex:adversarial-review` are marked
`disable-model-invocation`, so only the user can start them. The orchestrator's autonomous
path to Codex is `/codex:rescue` and the `codex:codex-rescue` agent, given a read-only
review request.

## Models

Roles map to model *families*, never to dated model IDs. The current mapping, how to pin it,
and what to do when a model is added, renamed, or retired live in
<https://github.com/NakaiKt/skills/blob/main/docs/model-policy.md>.
