---
description: Review an implementation with an independent Claude reviewer and an independent Codex reviewer, then reconcile. Use --final for the last review before calling the work done.
argument-hint: "[--final] [level 2|3] [branch, base ref, or paths]"
allowed-tools: Read, Grep, Glob, Bash, Agent, AskUserQuestion
---

Run a two-provider review of the implementation: $ARGUMENTS

Do not let either reviewer see the other's output.

## 1. Establish the diff
Determine exactly what is under review (`git diff`, `git diff <base>...HEAD`, or the paths
given) and state it in one line. Both reviewers review that same thing.

## 2. Claude review
Launch the `nakai-devkit:code-reviewer` agent on it.
For a Level 3 change or with `--final`, also launch `nakai-devkit:design-reviewer` on the
final state, to check the implementation did not drift from the approved design.

## 3. Codex review — independent
Delegate to the `codex:codex-rescue` agent with a **read-only** review request naming the
same diff, and ask for:

```
Verdict: approve | needs-attention
Blocking findings: file, line, concrete failing scenario, smallest fix
Non-blocking findings
Missing tests
Practical implementation risks
```

Do not include the Claude reviewer's output in that request.

`/codex:review` (schema-backed, git-diff scoped) can only be started by the user. Recommend
they run it for a Level 3 or `--final` review, and say why you cannot.

If Codex is unavailable, say so explicitly in the output rather than passing a Claude-only
review off as independent.

## 4. Reconcile
Same table as `/nakai-devkit:design-review`: Issue / Claude position / Codex position /
Evidence / Trade-offs / Risk if wrong / Decision. Evidence decides, not seniority.

Classify every finding as **blocking**, **non-blocking**, or **rejected** (with the reason).

## 5. Report
- What was reviewed, and by whom.
- Blocking findings still open.
- Whether every acceptance criterion is met.
- For `--final`: an explicit final decision, and the list of what was checked versus what
  remains unverified. Do not report "verified" for anything you did not actually run.
