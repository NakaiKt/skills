#!/usr/bin/env bash
# Package each skill as dist/<name>.zip for upload to the Claude apps
# (Settings -> Capabilities -> Skills -> Upload skill).
# Each archive contains a top-level <name>/ folder with SKILL.md inside.
# Usage: scripts/build-zips.sh [skill-name ...]   (no args = all skills)
set -eu

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)
command -v zip >/dev/null 2>&1 || die "'zip' is required (macOS ships it; on Debian/WSL: sudo apt install zip)"

dist="$ROOT/dist"
mkdir -p "$dist"

names=${*:-}
[ -n "$names" ] || names=$(list_skills "$ROOT")

# Skill names are constrained to [a-z0-9-] by valid_skill_name, so word
# splitting here is safe; the repo path is always quoted separately.
for name in $names; do
    if [ ! -f "$ROOT/skills/$name/SKILL.md" ]; then
        warn "skip $name: no skills/$name/SKILL.md"
        continue
    fi
    out="$dist/$name.zip"
    rm -f "$out"
    # Zip from skills/ so every entry sits under a top-level <name>/ folder.
    ( cd "$ROOT/skills" && zip -q -r "$out" "$name" -x '*.DS_Store' )
    say "built dist/$name.zip"
done

say "Done. Upload the .zip files from dist/ in the Claude app or claude.ai."
