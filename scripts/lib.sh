# Shared helpers for the POSIX-shell scripts in this repository.
# Sourced, never executed. Keep macOS (bash 3.2 / BSD userland) compatible:
# no associative arrays, no mapfile, no GNU-only flags.

repo_root() {
    # Resolve the repository root from this file's location, following symlinks.
    _src=${BASH_SOURCE[0]:-$0}
    while [ -L "$_src" ]; do
        _dir=$(cd -P "$(dirname "$_src")" && pwd)
        _src=$(readlink "$_src")
        case $_src in /*) ;; *) _src=$_dir/$_src ;; esac
    done
    cd -P "$(dirname "$_src")/.." && pwd
}

# Agent Skills naming rule: 1-64 chars, lowercase alphanumerics and single hyphens.
valid_skill_name() {
    case $1 in
        *[!a-z0-9-]* | -* | *- | *--*) return 1 ;;
        "") return 1 ;;
    esac
    [ ${#1} -le 64 ]
}

list_skills() {
    # Print every skills/<name> directory that actually contains a SKILL.md.
    for _d in "$1"/skills/*/; do
        [ -f "$_d/SKILL.md" ] || continue
        basename "$_d"
    done
}

say()  { printf '%s\n' "$*"; }
warn() { printf 'warn: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

# skill_desc <SKILL.md> -> the description as one line.
# Handles both `description: text` and a YAML block scalar (`description: |`).
skill_desc() {
    awk '
        NR==1 { if ($0 !~ /^---[[:space:]]*\r?$/) exit 1; next }
        /^---[[:space:]]*\r?$/ { exit }
        !inblk && /^description:[[:space:]]*/ {
            rest = $0
            sub(/^description:[[:space:]]*/, "", rest)
            sub(/\r$/, "", rest)
            if (rest ~ /^[|>][-+]?$/) { inblk = 1; next }
            gsub(/^["'"'"']|["'"'"']$/, "", rest)
            out = rest
            next
        }
        inblk {
            if ($0 ~ /^[^[:space:]]/) { inblk = 0; next }
            line = $0; sub(/\r$/, "", line)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            out = (out == "" ? line : out " " line)
            next
        }
        END { gsub(/[[:space:]]+/, " ", out); gsub(/^ | $/, "", out); print out }
    ' "$1"
}

# skill_body <SKILL.md> -> everything after the closing frontmatter delimiter.
skill_body() {
    awk 'NR==1 { next } !seen && /^---[[:space:]]*\r?$/ { seen=1; next } seen { print }' "$1"
}
