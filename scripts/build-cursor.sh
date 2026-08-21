#!/usr/bin/env bash
# Generate Cursor Project Rules (.cursor/rules/<name>.mdc) from skills/.
# Each skill becomes an "Agent Requested" rule: Cursor's agent pulls it in
# based on the description, mirroring how Claude selects Agent Skills.
#
#   Default:    dist/cursor/.cursor/rules/<name>.mdc   (self-contained, inspectable)
#   --project:  ./.cursor/rules/<name>.mdc in the current directory
#
# A skill's references/ folder is copied to .cursor/rules/<name>/references/ and
# the body's relative links are rewritten so they still resolve.
# Usage: scripts/build-cursor.sh [--project] [skill-name ...]   (no names = all)
set -eu

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)

project=0; names=""
for arg in ${1+"$@"}; do
    case $arg in
        --project) project=1 ;;
        -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
        -*)        die "unknown option: $arg" ;;
        *)         names="$names $arg" ;;
    esac
done

if [ "$project" -eq 1 ]; then base="$PWD"; else base="$ROOT/dist/cursor"; fi
rules_dir="$base/.cursor/rules"
mkdir -p "$rules_dir"

[ -n "$names" ] || names=$(list_skills "$ROOT")

for name in $names; do
    src="$ROOT/skills/$name"
    md="$src/SKILL.md"
    if [ ! -f "$md" ]; then warn "skip $name: no skills/$name/SKILL.md"; continue; fi

    desc=$(skill_desc "$md")
    out="$rules_dir/$name.mdc"

    # Cursor .mdc frontmatter: description drives auto-selection; alwaysApply
    # false with no globs = "Agent Requested" (the model decides when to load it).
    {
        printf -- '---\n'
        printf 'description: "%s"\n' "$(printf '%s' "$desc" | sed 's/\\/\\\\/g; s/"/\\"/g')"
        printf 'globs:\n'
        printf 'alwaysApply: false\n'
        printf -- '---\n\n'
        if [ -d "$src/references" ]; then
            # References live beside the rule; repoint the body's relative links.
            skill_body "$md" | sed "s|references/|$name/references/|g"
        else
            skill_body "$md"
        fi
        printf '\n'
    } > "$out"

    if [ -d "$src/references" ]; then
        rm -rf "$rules_dir/$name"
        mkdir -p "$rules_dir/$name"
        cp -R "$src/references" "$rules_dir/$name/references"
    fi

    say "built .cursor/rules/$name.mdc"
done

say ""
say "Done. Rules written under $rules_dir"
[ "$project" -eq 1 ] || say "Copy dist/cursor/.cursor into a project root, or re-run with --project from there."
say "Notion skills also need Cursor MCP configured (Settings -> MCP -> add the Notion server)."
