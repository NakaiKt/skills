---
description: Check that this machine's Claude Code and Codex setup is complete and consistent
argument-hint: ""
allowed-tools: Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/doctor.sh"), Read
---

Run the environment check:

```
bash "${CLAUDE_PLUGIN_ROOT}/scripts/doctor.sh"
```

Then read the output and tell the user, briefly:

1. Anything marked `FAIL` — what is broken and the exact command that fixes it.
2. Anything marked `WARN` — what is degraded and what it costs them. In particular, if the
   Codex model is not pinned, explain that Codex will run on whatever model its server
   currently defaults to, and that this can change or be retired without notice.
3. If everything passes, say so in one line. Do not pad it.

Do not change any configuration yourself unless the user asks.
