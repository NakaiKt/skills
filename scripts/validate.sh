#!/usr/bin/env bash
# Validate every skill under skills/ against the Agent Skills basics, and the
# plugin/marketplace manifests when the Claude Code CLI is available.
# Usage: scripts/validate.sh
set -eu

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)
fail=0

# Every skill directory in the repo: the portable skills, and the devkit plugin's.
skill_dirs() {
    for d in "$ROOT"/skills/*/ "$ROOT"/plugins/*/skills/*/; do
        [ -f "$d/SKILL.md" ] || continue
        printf '%s\n' "${d%/}"
    done
}

for dir in $(skill_dirs); do
    name=$(basename "$dir")
    md="$dir/SKILL.md"
    ok=1

    # Frontmatter must open on line 1.
    if [ "$(head -n 1 "$md" | tr -d '\r')" != "---" ]; then
        say "FAIL $name: SKILL.md must start with YAML frontmatter (---)"
        fail=1
        continue
    fi

    fm_name=$(sed -n 's/^name:[[:space:]]*\(.*\)$/\1/p' "$md" | head -n 1 | tr -d '\r')
    fm_desc=$(sed -n 's/^description:[[:space:]]*\(.*\)$/\1/p' "$md" | head -n 1 | tr -d '\r')

    if [ "$fm_name" != "$name" ]; then
        say "FAIL $name: frontmatter name '$fm_name' must equal folder name '$name'"
        fail=1; ok=0
    fi
    if ! valid_skill_name "$name"; then
        say "FAIL $name: name must be 1-64 lowercase alphanumerics with single hyphens"
        fail=1; ok=0
    fi
    if [ -z "$fm_desc" ]; then
        say "FAIL $name: description is required"
        fail=1; ok=0
    fi

    [ "$ok" -eq 1 ] && say "ok   $name"
done

# Directories under skills/ without a SKILL.md are a common mistake.
for d in "$ROOT"/skills/*/ "$ROOT"/plugins/*/skills/*/; do
    [ -d "$d" ] || continue
    if [ ! -f "$d/SKILL.md" ]; then
        say "FAIL $(basename "$d"): missing SKILL.md"
        fail=1
    fi
done

# Devkit agents and commands must carry frontmatter with a description.
for f in "$ROOT"/plugins/*/agents/*.md "$ROOT"/plugins/*/commands/*.md; do
    [ -f "$f" ] || continue
    rel=${f#"$ROOT"/}
    if [ "$(head -n 1 "$f" | tr -d '\r')" != "---" ]; then
        say "FAIL $rel: must start with YAML frontmatter (---)"; fail=1; continue
    fi
    if [ -z "$(skill_desc "$f")" ]; then
        say "FAIL $rel: description is required"; fail=1; continue
    fi
    # Model must be a family alias, never a dated model ID (see docs/model-policy.md).
    m=$(sed -n 's/^model:[[:space:]]*\(.*\)$/\1/p' "$f" | head -n 1 | tr -d '\r')
    case "$m" in
        ""|opus|sonnet|haiku|fable|inherit) ;;
        *) say "FAIL $rel: model '$m' must be a family alias (opus|sonnet|haiku|fable|inherit), not a pinned ID"; fail=1; continue ;;
    esac
    say "ok   $rel"
done

# Shell scripts must parse.
for f in "$ROOT"/scripts/*.sh "$ROOT"/plugins/*/scripts/*.sh; do
    [ -f "$f" ] || continue
    if bash -n "$f" 2>/dev/null; then
        say "ok   ${f#"$ROOT"/}"
    else
        say "FAIL ${f#"$ROOT"/}: bash syntax error"; fail=1
    fi
done

# Manifests: prefer the official validator, fall back to a JSON parse.
if command -v claude >/dev/null 2>&1; then
    say ""
    say "-- claude plugin validate --"
    claude plugin validate "$ROOT" || fail=1
    claude plugin validate "$ROOT/plugins/devkit" || fail=1
elif command -v python3 >/dev/null 2>&1; then
    for j in "$ROOT/.claude-plugin/marketplace.json" "$ROOT/.claude-plugin/plugin.json" \
             "$ROOT/plugins/devkit/.claude-plugin/plugin.json" \
             "$ROOT/plugins/devkit/hooks/hooks.json"; do
        [ -f "$j" ] || continue
        if python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$j"; then
            say "ok   $(basename "$(dirname "$j")")/$(basename "$j")"
        else
            say "FAIL $j: invalid JSON"; fail=1
        fi
    done
else
    warn "neither 'claude' nor 'python3' found; skipped manifest validation"
fi

[ "$fail" -eq 0 ] || die "Validation failed."
say ""
say "All checks passed."
