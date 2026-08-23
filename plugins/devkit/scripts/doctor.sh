#!/usr/bin/env bash
# Environment check for the personal Claude Code setup. Read-only: reports, never fixes.
# Exit code 0 always — this is a report, not a gate.
# Usage: bash doctor.sh
set -u

pass() { printf 'PASS  %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; }
fail() { printf 'FAIL  %s\n' "$*"; }
note() { printf '      %s\n' "$*"; }

printf '== platform ==\n'
pass "$(uname -s) $(uname -m)"
case "$(uname -r | tr '[:upper:]' '[:lower:]')" in
    *microsoft*|*wsl*) note "WSL detected" ;;
esac

printf '\n== claude code ==\n'
if command -v claude >/dev/null 2>&1; then
    pass "claude $(claude --version 2>/dev/null | head -n 1)"
else
    fail "claude CLI not on PATH"
    note "install: https://code.claude.com/docs"
fi

printf '\n== plugins ==\n'
if command -v claude >/dev/null 2>&1; then
    plugins=$(claude plugin list 2>/dev/null || true)
    for p in nakai-skills nakai-devkit; do
        # Anchor on the full plugin id: a bare "nakai-skills" also matches the
        # "nakai-devkit@nakai-skills" line and would report a false PASS.
        if printf '%s' "$plugins" | grep -q "[> ]$p@"; then
            pass "$p installed"
        else
            fail "$p not installed"
            note "fix: claude plugin marketplace add NakaiKt/skills && claude plugin install $p@nakai-skills"
        fi
    done
    if printf '%s' "$plugins" | grep -q "[> ]codex@"; then
        pass "codex plugin installed"
    else
        warn "codex plugin not installed - independent second-provider review is unavailable"
        note "fix: claude plugin marketplace add openai/codex-plugin-cc && claude plugin install codex@openai-codex"
    fi
else
    warn "skipped (no claude CLI)"
fi

printf '\n== codex ==\n'
if command -v codex >/dev/null 2>&1; then
    pass "codex $(codex --version 2>/dev/null | head -n 1)"
    if [ -f "$HOME/.codex/auth.json" ] || [ -n "${OPENAI_API_KEY:-}" ]; then
        pass "codex credentials present"
    else
        fail "codex is not authenticated"
        note "fix: codex login   (or set OPENAI_API_KEY)"
    fi
    cfg="$HOME/.codex/config.toml"
    if [ -f "$cfg" ] && grep -Eq '^[[:space:]]*model[[:space:]]*=' "$cfg"; then
        pass "codex model pinned: $(grep -E '^[[:space:]]*model[[:space:]]*=' "$cfg" | head -n 1 | tr -d ' ')"
    else
        warn "codex model is not pinned in ~/.codex/config.toml"
        note "Codex will use its server-chosen default, which can change or be retired."
        note "See https://github.com/NakaiKt/skills/blob/main/docs/model-policy.md before choosing a value."
    fi
    if [ -f "$cfg" ] && grep -Eq '^[[:space:]]*model_reasoning_effort[[:space:]]*=' "$cfg"; then
        pass "codex reasoning effort pinned: $(grep -E '^[[:space:]]*model_reasoning_effort[[:space:]]*=' "$cfg" | head -n 1 | tr -d ' ')"
    else
        warn "model_reasoning_effort is not pinned in ~/.codex/config.toml"
    fi
else
    warn "codex CLI not on PATH - Claude-only review; no independent second provider"
    note "fix: npm install -g @openai/codex && codex login"
fi

printf '\n== claude model policy ==\n'
settings="$HOME/.claude/settings.json"
if [ -f "$settings" ]; then
    pass "user settings present: $settings"
    for v in ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL; do
        if grep -q "$v" "$settings"; then
            pass "$v is pinned in settings.json"
        else
            note "$v not pinned - the 'opus'/'sonnet' alias tracks the newest release."
        fi
    done
else
    note "no ~/.claude/settings.json - aliases track the newest release in each family."
fi
note "This is a choice, not an error. See https://github.com/NakaiKt/skills/blob/main/docs/model-policy.md"

printf '\n== delegation policy ==\n'
if [ -f "$HOME/.claude/nakai-devkit-off" ]; then
    warn "policy injection is disabled (~/.claude/nakai-devkit-off exists)"
else
    # Actually run the hook script rather than just checking the off switch, so a
    # broken policy.sh or a missing policy file is reported instead of assumed fine.
    here=$(cd "$(dirname "$0")" && pwd)
    out=$(CLAUDE_PLUGIN_ROOT="$(dirname "$here")" bash "$here/policy.sh" 2>/dev/null | wc -c | tr -d ' ')
    if [ "${out:-0}" -gt 0 ]; then
        pass "policy injection is on ($out bytes)"
    else
        fail "policy.sh produced no output - the session-start policy is not being injected"
        note "check that policy/global-policy.md exists in the installed plugin"
    fi
fi

exit 0
