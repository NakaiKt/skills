#!/usr/bin/env bash
# SessionStart hook: print the delegation policy on stdout. Claude Code adds a
# SessionStart hook's plain stdout to the session context, so no JSON is needed.
# Fails open: any problem means an empty session context, never a blocked start.
#
# Off switch (works for GUI launches too, unlike an env var):
#   touch ~/.claude/nakai-devkit-off
set -u

[ -f "${HOME:-}/.claude/nakai-devkit-off" ] && exit 0
[ "${NAKAI_DEVKIT_POLICY:-on}" = "off" ] && exit 0

policy="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}/policy/global-policy.md"
[ -r "$policy" ] || exit 0
cat "$policy" 2>/dev/null || true
exit 0
