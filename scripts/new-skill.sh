#!/usr/bin/env bash
# Scaffold a new skill from templates/skill-template.
# Usage: scripts/new-skill.sh <skill-name>
set -eu

. "$(dirname "$0")/lib.sh"
usage() { sed -n '2,/^set -eu$/p' "$0" | sed '$d'; exit 0; }
ROOT=$(repo_root)

name=${1:-}
case $name in -h|--help) usage ;; esac
[ -n "$name" ] || die "usage: scripts/new-skill.sh <skill-name>"
valid_skill_name "$name" || die "invalid name '$name'. Use lowercase letters, numbers, and single hyphens only."

dest="$ROOT/skills/$name"
[ -e "$dest" ] && die "skill already exists: $dest"

cp -R "$ROOT/templates/skill-template" "$dest"

# Set the name in the frontmatter to match the folder (portable in-place edit).
md="$dest/SKILL.md"
tmp="$md.tmp.$$"
sed "s/^name: skill-template$/name: $name/" "$md" > "$tmp" && mv "$tmp" "$md"

say "Created skills/$name/SKILL.md"
say "Next: edit the description and instructions, then run scripts/validate.sh"
