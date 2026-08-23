---
description: Review a design with an independent Claude reviewer and an independent Codex reviewer, then reconcile their findings
argument-hint: "[level 2|3] [what is under review, or a path to the design doc]"
allowed-tools: Read, Grep, Glob, Bash, Write, Agent, AskUserQuestion
# Bash is broad on purpose: reviewers run the repository's own checks. The grant
# clears on your next message.
---

Run a two-provider design review of: $ARGUMENTS

Do this in order. Do not skip step 1, and do not let either reviewer see the other's output.

## 1. Freeze the artifact
Write the design under review to a single file (default `.design-review.md` in the repo, or
reuse the path the user gave). Both reviewers read that same file. If the design only exists
in this conversation, write it out now — a review of an unwritten design is not reproducible.

## 2. Claude review — launch and do not summarize yet
Launch the `nakai-devkit:design-reviewer` agent on that file. Let it run.

## 3. Codex review — independent, from the same file
`/codex:review` and `/codex:adversarial-review` are marked `disable-model-invocation`, so
you cannot start them; only the user can type them. Use the path you *can* take:

Delegate to the `codex:codex-rescue` agent with a **read-only** request. Say explicitly that
this is review, diagnosis, and research with no edits — that keeps the run read-only. Give it
the artifact path and ask for exactly this shape back:

```
Verdict: approve | needs-attention
Blocking findings: each with why it blocks and the smallest fix
Non-blocking findings
Implementation feasibility concerns
Edge cases and testability concerns
```

Do not paste the Claude reviewer's findings into this request.

If Codex is unavailable (no `codex` CLI, not logged in, plugin not installed), run
`/nakai-devkit:doctor`, then continue with the Claude review alone and **state plainly in the
output that no independent second-provider review was obtained**. Do not present a
single-provider review as an independent one.

For a Level 3 change, also tell the user they can run `/codex:adversarial-review` themselves
for a stronger, schema-backed challenge — you cannot start it for them.

## 4. Reconcile
Only now put the two sets of findings side by side.

| Issue | Claude position | Codex position | Evidence | Trade-offs | Risk if wrong | Decision |
|---|---|---|---|---|---|---|

- No majority vote, and no "Opus outranks Codex". Compare the evidence.
- Evidence means a file, a line, a document, or a reproduction — not an assertion.
- Agreement between the two is not proof; both can be wrong the same way.
- Where the evidence is thin on both sides, investigate before deciding.
- Record decisions for findings you deliberately accept without fixing, and why.

## 5. Gate
State clearly whether the design is approved. Do not proceed to implementation while a
blocking finding is open. List the acceptance criteria the implementation will be judged
against before you finish.
