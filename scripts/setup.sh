#!/usr/bin/env bash
# One-time setup for a new machine (macOS or Linux/WSL).
# Idempotent: safe to re-run. Never overwrites an existing configuration value.
#
# Usage: scripts/setup.sh [--dev] [--guardrails]
#   --dev         also symlink skills/ into ~/.claude/skills for live editing
#   --guardrails  print how to pin the Claude and Codex models (writes nothing)
set -eu

. "$(dirname "$0")/lib.sh"
usage() { sed -n '2,/^set -eu$/p' "$0" | sed '$d'; exit 0; }
ROOT=$(repo_root)

MARKETPLACE=NakaiKt/skills
dev=0; guardrails=0; failed=0
for arg in ${1+"$@"}; do
    case $arg in
        --dev)        dev=1 ;;
        --guardrails) guardrails=1 ;;
        -h|--help)    usage ;;
        *)            die "unknown option: $arg" ;;
    esac
done

command -v claude >/dev/null 2>&1 || die "Claude Code CLI not found. Install it first: https://code.claude.com/docs"

say "== 1. marketplace =="
# Note: `cmd | sed` reports sed's status, so capture first and test the real one.
if out=$(claude plugin marketplace add "$MARKETPLACE" 2>&1); then
    printf '%s\n' "$out" | sed 's/^/   /'
else
    printf '%s\n' "$out" | sed 's/^/   /'
    warn "   marketplace add failed; add it manually: claude plugin marketplace add $MARKETPLACE"
    failed=1
fi

say "== 2. plugins =="
# `plugin install` is a no-op when the plugin is already present at this version.
for p in nakai-skills nakai-devkit; do
    if out=$(claude plugin install "$p@nakai-skills" 2>&1); then
        printf '%s\n' "$out" | sed 's/^/   /'
    else
        printf '%s\n' "$out" | sed 's/^/   /'
        warn "   could not install $p; run it manually: claude plugin install $p@nakai-skills"
        failed=1
    fi
done

say "== 3. environment check =="
if out=$("$ROOT/plugins/devkit/scripts/doctor.sh" 2>&1); then
    printf '%s\n' "$out" | sed 's/^/   /'
    printf '%s' "$out" | grep -q '^FAIL' && failed=1
else
    warn "   doctor.sh did not run cleanly"
    failed=1
fi

if [ "$dev" -eq 1 ]; then
    say ""
    say "== 4. development links =="
    "$ROOT/scripts/install-local.sh" | sed 's/^/   /'
fi

if [ "$guardrails" -eq 1 ]; then
    say ""
    say "== 5. model pinning =="
    settings="$HOME/.claude/settings.json"
    say "   Model selection is not written automatically - editing your settings is your call."
    say "   To stop the 'opus'/'sonnet' aliases from following a new release, pin them in"
    say "   $settings:"
    say ""
    say '     { "env": { "ANTHROPIC_DEFAULT_OPUS_MODEL": "<opus model id>",'
    say '                "ANTHROPIC_DEFAULT_SONNET_MODEL": "<sonnet model id>" } }'
    say ""
    say "   Pin Codex the same way in ~/.codex/config.toml:"
    say ""
    say '     model = "<codex model>"'
    say '     model_reasoning_effort = "medium"'
    say ""
    say "   Read docs/model-policy.md first - pinning has a cost of its own."
fi

say ""
if [ "$failed" -eq 0 ]; then
    say "Done. Restart Claude Code, then run /nakai-devkit:doctor in a session to re-check."
else
    say "Finished with problems (see the warnings and FAIL lines above)."
    exit 1
fi
