#!/usr/bin/env bash
# Install skills into a Claude Code skills directory without the plugin system,
# by symlinking each skill folder so edits take effect live.
#   Personal (default): ~/.claude/skills/<name>   (all your projects)
#   Project:  --project -> ./.claude/skills/<name> in the current repo
# Use --copy to copy instead of link.
# Usage: scripts/install-local.sh [--project] [--copy] [--force] [skill-name ...]
set -eu

. "$(dirname "$0")/lib.sh"
usage() { sed -n '2,/^set -eu$/p' "$0" | sed '$d'; exit 0; }
ROOT=$(repo_root)

project=0; copy=0; force=0; names=""
for arg in ${1+"$@"}; do
    case $arg in
        --project) project=1 ;;
        --copy)    copy=1 ;;
        --force)   force=1 ;;
        -h|--help) usage ;;
        -*)        die "unknown option: $arg" ;;
        *)         names="$names $arg" ;;
    esac
done

if [ "$project" -eq 1 ]; then
    target_base="$PWD/.claude/skills"
else
    target_base="$HOME/.claude/skills"
fi

[ -n "$names" ] || names=$(list_skills "$ROOT")

mkdir -p "$target_base"

# Skill names are constrained to [a-z0-9-] by valid_skill_name, so word
# splitting here is safe; the repo path is always quoted separately.
for name in $names; do
    src="$ROOT/skills/$name"
    if [ ! -f "$src/SKILL.md" ]; then
        warn "skip $name: no such skill"
        continue
    fi
    dest="$target_base/$name"
    if [ -L "$dest" ]; then
        rm "$dest"                       # remove the link only, never its target
    elif [ -e "$dest" ]; then
        if [ "$force" -eq 1 ]; then
            rm -rf "$dest"
        else
            warn "skip $name: $dest exists and is not a symlink (use --force to replace)"
            continue
        fi
    fi
    if [ "$copy" -eq 1 ]; then
        cp -R "$src" "$dest"
        say "copied  $name -> $dest"
    else
        ln -s "$src" "$dest"
        say "linked  $name -> $dest"
    fi
done

say "Done. Restart Claude Code if the skills directory did not exist before."
