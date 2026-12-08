#!/usr/bin/env bash
# Manage per-effort orchestrate state, git-worktree pointers, scratch dirs, and archiving.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
script_path="$script_dir/$(basename -- "${BASH_SOURCE[0]}")"

root="${ORCHESTRATE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/agents/orchestrate}"
legacy_root="${ORCHESTRATE_LEGACY_STATE_DIR:-$HOME/.claude/state/orchestrate}"

has_distinct_legacy() {
    [[ -d "$legacy_root" ]] || return 1
    [[ "$legacy_root" != "$root" ]] || return 1
    if [[ -d "$root" ]]; then
        local r_real l_real
        r_real="$(cd -- "$root" && pwd -P)"
        l_real="$(cd -- "$legacy_root" && pwd -P)"
        [[ "$l_real" != "$r_real" ]] || return 1
    fi
    return 0
}

hash8() {
    local digest
    if command -v shasum >/dev/null 2>&1; then
        digest="$(printf '%s' "$1" | shasum -a 256)"
    elif command -v sha256sum >/dev/null 2>&1; then
        digest="$(printf '%s' "$1" | sha256sum)"
    else
        echo "orchestrate-state.sh: neither shasum nor sha256sum found" >&2
        return 1
    fi
    printf '%s\n' "${digest:0:8}"
}

validate_slug() {
    local slug="${1:-}"
    local LC_ALL=C
    if [[ -z "$slug" || ! "$slug" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        echo "orchestrate-state.sh: invalid slug '$slug' (expected ^[a-z0-9][a-z0-9-]*$)" >&2
        return 1
    fi
}

validate_date() {
    local d="${1:-}"
    local LC_ALL=C
    if [[ -z "$d" || ! "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
        echo "orchestrate-state.sh: invalid date '$d' (expected YYYY-MM-DD)" >&2
        return 1
    fi
}

resolve_wt() {
    local dir="${1:-$PWD}" wt=""
    if [[ ! -d "$dir" ]]; then
        echo "orchestrate-state.sh: directory does not exist: $dir" >&2
        return 1
    fi
    if wt="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" && [[ -n "$wt" && -d "$wt" ]]; then
        (cd -- "$wt" && pwd -P)
    else
        (cd -- "$dir" && pwd -P)
    fi
}

pointer_key_for_wt() {
    local wt="$1" base safe_base h
    base="$(basename -- "$wt")"
    safe_base="$(printf '%s' "$base" | LC_ALL=C sed -e 's/[^A-Za-z0-9._-]/_/g' -e 's/^[-.]*//')"
    h="$(hash8 "$wt")"
    printf '%s__%s\n' "$safe_base" "$h"
}

pointer_path_for_wt() {
    local wt="$1" key
    key="$(pointer_key_for_wt "$wt")"
    printf '%s/worktrees/%s\n' "$root" "$key"
}

legacy_pointer_name_for_wt() {
    printf '%s.md\n' "$(printf '%s' "$1" | tr '/' '-')"
}

read_pointer_field() {
    local file="$1" prefix="$2: " line val
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        if [[ "$line" == "$prefix"* ]]; then
            val="${line#"$prefix"}"
            printf '%s\n' "$val"
            return 0
        fi
    done < "$file"
    return 1
}

active_kind="none"
active_slug=""
active_pointer=""

resolve_active() {
    local wt="$1" ptr legacy_name candidate first slug
    active_kind="none"
    active_slug=""
    active_pointer=""

    ptr="$(pointer_path_for_wt "$wt")"
    if [[ -f "$ptr" ]]; then
        slug="$(read_pointer_field "$ptr" "active" || true)"
        slug="${slug%%[[:space:]]*}"
        if [[ -n "$slug" ]]; then
            active_kind="slug"
            active_slug="$slug"
            active_pointer="$ptr"
            return 0
        fi
    fi

    legacy_name="$(legacy_pointer_name_for_wt "$wt")"
    candidate=""
    if [[ -f "$root/$legacy_name" ]]; then
        candidate="$root/$legacy_name"
    elif has_distinct_legacy && [[ -f "$legacy_root/$legacy_name" ]]; then
        candidate="$legacy_root/$legacy_name"
    fi

    if [[ -n "$candidate" ]]; then
        first=""
        IFS= read -r first < "$candidate" || true
        first="${first%$'\r'}"
        if [[ "$first" == "active: "* ]]; then
            slug="${first#active: }"
            slug="${slug%%[[:space:]]*}"
            if [[ -n "$slug" ]]; then
                active_kind="slug"
                active_slug="$slug"
                active_pointer="$candidate"
                return 0
            fi
        else
            active_kind="legacy_inline"
            active_pointer="$candidate"
            return 0
        fi
    fi
}

has_legacy_pointer_in_dir() {
    local dir="$1" target_slug="$2" f first slug
    [[ -d "$dir" ]] || return 1
    for f in "$dir"/*.md; do
        [[ -f "$f" ]] || continue
        first=""
        IFS= read -r first < "$f" || true
        first="${first%$'\r'}"
        if [[ "$first" == "active: "* ]]; then
            slug="${first#active: }"
            slug="${slug%%[[:space:]]*}"
            if [[ "$slug" == "$target_slug" ]]; then
                return 0
            fi
        fi
    done
    return 1
}

is_effort_active_elsewhere() {
    local target_slug="$1" p p_slug p_wt
    if [[ -d "$root/worktrees" ]]; then
        for p in "$root"/worktrees/*; do
            [[ -f "$p" ]] || continue
            p_slug="$(read_pointer_field "$p" "active" || true)"
            p_slug="${p_slug%%[[:space:]]*}"
            [[ "$p_slug" == "$target_slug" ]] || continue
            p_wt="$(read_pointer_field "$p" "worktree" || true)"
            if [[ -n "$p_wt" && -d "$p_wt" ]]; then
                return 0
            fi
        done
    fi
    if has_legacy_pointer_in_dir "$root" "$target_slug"; then
        return 0
    fi
    if has_distinct_legacy && has_legacy_pointer_in_dir "$legacy_root" "$target_slug"; then
        return 0
    fi
    return 1
}

remove_legacy_pointer_for_wt_in_dir() {
    local dir="$1" wt="$2" legacy_name f first
    [[ -d "$dir" ]] || return 0
    legacy_name="$(legacy_pointer_name_for_wt "$wt")"
    f="$dir/$legacy_name"
    [[ -f "$f" ]] || return 0
    first=""
    IFS= read -r first < "$f" || true
    first="${first%$'\r'}"
    if [[ -z "$first" || "$first" == "active: "* ]]; then
        rm -f -- "$f"
    fi
}

remove_matching_legacy_pointers_in_dir() {
    local dir="$1" target_slug="$2" f first slug
    [[ -d "$dir" ]] || return 0
    for f in "$dir"/*.md; do
        [[ -f "$f" ]] || continue
        first=""
        IFS= read -r first < "$f" || true
        first="${first%$'\r'}"
        if [[ "$first" == "active: "* ]]; then
            slug="${first#active: }"
            slug="${slug%%[[:space:]]*}"
            if [[ "$slug" == "$target_slug" ]]; then
                rm -f -- "$f"
            fi
        fi
    done
}

cmd_worktree_root() {
    resolve_wt "${1:-$PWD}"
}

cmd_pointer_path() {
    local wt
    wt="$(resolve_wt "${1:-$PWD}")"
    pointer_path_for_wt "$wt"
}

cmd_scratch_dir() {
    local slug="${1:-}"
    validate_slug "$slug"
    mkdir -p -- "$root/scratch/$slug"
    printf '%s/scratch/%s\n' "$root" "$slug"
}

retire_legacy_pointers_for_wt() {
    local wt="$1"
    remove_legacy_pointer_for_wt_in_dir "$root" "$wt"
    if has_distinct_legacy && [[ -w "$legacy_root" ]]; then
        remove_legacy_pointer_for_wt_in_dir "$legacy_root" "$wt"
    fi
}

cmd_set() {
    local slug="${1:-}" dir="${2:-$PWD}" wt ptr tmp
    validate_slug "$slug"
    wt="$(resolve_wt "$dir")"
    ptr="$(pointer_path_for_wt "$wt")"
    mkdir -p -- "$root/efforts/archive" "$root/worktrees" "$root/scratch/$slug"
    tmp="$(mktemp "$root/worktrees/.tmp.XXXXXX")"
    printf 'worktree: %s\nactive: %s\n' "$wt" "$slug" > "$tmp"
    mv -f -- "$tmp" "$ptr"
    retire_legacy_pointers_for_wt "$wt"
    printf '%s\n' "$ptr"
}

cmd_clear() {
    local wt ptr
    wt="$(resolve_wt "${1:-$PWD}")"
    ptr="$(pointer_path_for_wt "$wt")"
    rm -f -- "$ptr"
    retire_legacy_pointers_for_wt "$wt"
}

cmd_archive() {
    local slug="${1:-}" archive_date="${2:-$(date +%F)}" src="" dest p p_slug
    validate_slug "$slug"
    validate_date "$archive_date"

    if [[ -f "$root/efforts/$slug.md" ]]; then
        src="$root/efforts/$slug.md"
    elif has_distinct_legacy && [[ -f "$legacy_root/efforts/$slug.md" ]]; then
        src="$legacy_root/efforts/$slug.md"
    else
        echo "orchestrate-state.sh: effort file does not exist for slug '$slug' (checked $root/efforts/$slug.md)" >&2
        return 1
    fi

    dest="$root/efforts/archive/${archive_date}_${slug}.md"
    if [[ -e "$dest" ]]; then
        echo "orchestrate-state.sh: archive file already exists: $dest" >&2
        return 1
    fi

    mkdir -p -- "$root/efforts/archive"
    mv -- "$src" "$dest"

    if [[ -d "$root/worktrees" ]]; then
        for p in "$root"/worktrees/*; do
            [[ -f "$p" ]] || continue
            p_slug="$(read_pointer_field "$p" "active" || true)"
            p_slug="${p_slug%%[[:space:]]*}"
            if [[ "$p_slug" == "$slug" ]]; then
                rm -f -- "$p"
            fi
        done
    fi

    remove_matching_legacy_pointers_in_dir "$root" "$slug"
    if has_distinct_legacy && [[ -w "$legacy_root" ]]; then
        remove_matching_legacy_pointers_in_dir "$legacy_root" "$slug"
    fi

    printf '%s\n' "$dest"
}

cmd_active() {
    local wt
    wt="$(resolve_wt "${1:-$PWD}")"
    resolve_active "$wt"
    if [[ "$active_kind" == "slug" ]]; then
        printf '%s\n' "$active_slug"
    elif [[ "$active_kind" == "legacy_inline" ]]; then
        printf 'LEGACY:%s\n' "$active_pointer"
    fi
}

cmd_render_context() {
    local wt slug effort_file paused seen efforts_dir f other
    local efforts_dirs
    wt="$(resolve_wt "${1:-$PWD}")"
    resolve_active "$wt"
    if [[ "$active_kind" == "none" ]]; then
        return 0
    fi
    if [[ "$active_kind" == "legacy_inline" ]]; then
        printf 'Orchestrator state for this session (from the orchestrate skill). You are the design owner and orchestrator; delegate implementation to workers per the orchestrate skill. Move %s to %s/efforts/<slug>.md and archive finished efforts with orchestrate-state.sh archive <slug>.\n\n' "$active_pointer" "$root"
        cat -- "$active_pointer"
        return 0
    fi

    slug="$active_slug"
    effort_file=""
    if [[ -f "$root/efforts/$slug.md" ]]; then
        effort_file="$root/efforts/$slug.md"
    elif has_distinct_legacy && [[ -f "$legacy_root/efforts/$slug.md" ]]; then
        effort_file="$legacy_root/efforts/$slug.md"
    fi

    if [[ -n "$effort_file" ]]; then
        printf 'Orchestrator state for effort %s (from the orchestrate skill). You are the design owner and orchestrator; delegate implementation to workers per the orchestrate skill. State file: %s. Pointer: %s. When this effort is finished, archive it with %s archive %s (never delete effort files).\n\n' "$slug" "$effort_file" "$active_pointer" "$script_path" "$slug"
        cat -- "$effort_file"
    else
        printf 'Orchestrate pointer %s names effort %s, but %s/efforts/%s.md is missing. Ask the user whether to resume another effort or clear the pointer.\n' "$active_pointer" "$slug" "$root" "$slug"
    fi

    paused=""
    seen="|"
    if has_distinct_legacy; then
        efforts_dirs=("$root/efforts" "$legacy_root/efforts")
    else
        efforts_dirs=("$root/efforts")
    fi
    for efforts_dir in "${efforts_dirs[@]}"; do
        [[ -d "$efforts_dir" ]] || continue
        for f in "$efforts_dir"/*.md; do
            [[ -f "$f" ]] || continue
            other="$(basename -- "$f" .md)"
            [[ "$other" != "$slug" ]] || continue
            [[ "$seen" != *"|$other|"* ]] || continue
            seen="${seen}${other}|"
            if is_effort_active_elsewhere "$other"; then
                continue
            fi
            paused="${paused:+$paused, }$other"
        done
    done
    if [[ -n "$paused" ]]; then
        printf '\nPaused orchestrate efforts (resume with /orchestrate resume <slug>): %s\n' "$paused"
    fi
}

usage() {
    cat >&2 <<'EOF'
usage: orchestrate-state.sh <subcommand> [args...]
  worktree-root [<dir>]
  pointer-path [<dir>]
  scratch-dir <slug>
  set <slug> [<dir>]
  clear [<dir>]
  archive <slug> [<date>]
  active [<dir>]
  render-context [<dir>]
EOF
}

subcmd="${1:-}"
shift || true
case "$subcmd" in
    worktree-root)  cmd_worktree_root "$@" ;;
    pointer-path)   cmd_pointer_path "$@" ;;
    scratch-dir)    cmd_scratch_dir "$@" ;;
    set)            cmd_set "$@" ;;
    clear)          cmd_clear "$@" ;;
    archive)        cmd_archive "$@" ;;
    active)         cmd_active "$@" ;;
    render-context) cmd_render_context "$@" ;;
    -h|--help)      usage; exit 0 ;;
    *)              usage; exit 1 ;;
esac
