#!/usr/bin/env bash
# Generate an AGENTS.md index (for OpenAI Codex) from skills/.
# Codex has no description-based skill selection, so AGENTS.md stays a light,
# always-on index: it lists each skill's trigger and tells the agent to read that
# skill's full SKILL.md before acting. The sources are copied to .codex/skills/
# so the pointers resolve.
#
#   Default:    dist/codex/AGENTS.md + dist/codex/.codex/skills/
#   --project:  ./AGENTS.md + ./.codex/skills/ in the current directory
#
# Usage: scripts/build-codex.sh [--project] [skill-name ...]   (no names = all)
set -eu

. "$(dirname "$0")/lib.sh"
ROOT=$(repo_root)

project=0; names=""
for arg in ${1+"$@"}; do
    case $arg in
        --project) project=1 ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        -*)        die "unknown option: $arg" ;;
        *)         names="$names $arg" ;;
    esac
done

if [ "$project" -eq 1 ]; then base="$PWD"; else base="$ROOT/dist/codex"; fi
skills_copy="$base/.codex/skills"
mkdir -p "$skills_copy"

[ -n "$names" ] || names=$(list_skills "$ROOT")

out="$base/AGENTS.md"
{
    printf '# Agent Skills (Codex)\n\n'
    printf 'このファイルは `skills/` から自動生成した索引。以下のスキルのどれかの発動\n'
    printf '条件に当てはまる作業に入ったら、まず該当スキルの SKILL.md 全文を読み、\n'
    printf 'その手順・基準に従って進める。索引の説明だけで判断しない。\n\n'
    printf 'Notion 系スキル（notion-*）は Notion への読み書きを前提とする。Codex の\n'
    printf 'MCP 設定（`~/.codex/config.toml` の `[mcp_servers.*]`）で Notion サーバーを\n'
    printf '繋いでから使うこと。\n\n'
    printf '| スキル | 発動条件 / 用途 | 全文 |\n'
    printf '|---|---|---|\n'
} > "$out"

for name in $names; do
    src="$ROOT/skills/$name"
    md="$src/SKILL.md"
    if [ ! -f "$md" ]; then warn "skip $name: no skills/$name/SKILL.md"; continue; fi

    rm -rf "${skills_copy:?}/$name"
    cp -R "$src" "$skills_copy/$name"

    # Keep the table cell single-line and pipe-safe.
    desc=$(skill_desc "$md" | sed 's/|/\\|/g')
    printf '| %s | %s | `.codex/skills/%s/SKILL.md` |\n' "$name" "$desc" "$name" >> "$out"
    say "indexed $name"
done
printf '\n' >> "$out"

say ""
say "Done. Wrote $out and copied skills to $skills_copy"
[ "$project" -eq 1 ] || say "Copy dist/codex/AGENTS.md and dist/codex/.codex into a project root, or re-run with --project from there."
