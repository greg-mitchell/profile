#!/usr/bin/env bash
set -u

profile_root="$(cd "$(dirname "$0")/.." && pwd)"
state_sh="$profile_root/agents/hooks/orchestrate-state.sh"
compact_sh="$profile_root/agents/hooks/orchestrate-compact.sh"
install_sh="$profile_root/agents/install.sh"

suite="$(mktemp -d /private/tmp/agents-test.XXXXXX)"
export HOME="$suite/guard-home"
export XDG_STATE_HOME="$HOME/.local/state"

passed=0
failed=0

setup() {
    case_dir="$(mktemp -d "$suite/case.XXXXXX")"
    export HOME="$case_dir/home"
    export XDG_STATE_HOME="$HOME/.local/state"
    unset ORCHESTRATE_STATE_DIR ORCHESTRATE_LEGACY_STATE_DIR
    mkdir -p "$HOME"
    git init -q -b main "$case_dir/core"
    git -C "$case_dir/core" config user.name Test
    git -C "$case_dir/core" config user.email test@example.invalid
    mkdir -p "$case_dir/core/service/api"
    echo init > "$case_dir/core/service/api/file"
    git -C "$case_dir/core" add .
    git -C "$case_dir/core" commit -qm initial
}

check() {
    local name="$1"
    setup
    if ( "$name" ) > "$case_dir/output" 2>&1; then
        echo "PASS $name"
        passed=$((passed + 1))
    else
        echo "FAIL $name"
        cat "$case_dir/output"
        failed=$((failed + 1))
    fi
}

run_compact() {
    local cwd="$1"
    jq -nc --arg cwd "$cwd" '{cwd: $cwd}' | bash "$compact_sh"
}

test_install_when_clean_home_creates_expected_links_and_rendered_files() {
    bash "$install_sh" || return 1

    [[ -L "$HOME/.claude/settings.json" ]] || return 1
    [[ -L "$HOME/.claude/statusline.sh" ]] || return 1
    [[ -L "$HOME/.claude/hooks" ]] || return 1
    [[ -L "$HOME/.claude/CLAUDE.md" ]] || return 1
    [[ -L "$HOME/.claude/skills/orchestrate" ]] || return 1
    [[ -L "$HOME/.codex/skills/orchestrate" ]] || return 1
    [[ -L "$HOME/.config/fish/functions/claude.fish" ]] || return 1

    local agent_count=0 f first
    for f in "$HOME"/.claude/agents/*.md; do
        [[ -f "$f" ]] || return 1
        IFS= read -r first < "$f" || return 1
        [[ "$first" == "---" ]] || { echo "Expected --- on line 1 of $f, got: $first"; return 1; }
        agent_count=$((agent_count + 1))
    done
    [[ $agent_count -ge 5 ]] || { echo "Expected >=5 rendered agents, got $agent_count"; return 1; }

    [[ -f "$HOME/.codex/AGENTS.md" ]] || return 1
    grep -qF "Working defaults" "$HOME/.codex/AGENTS.md" || return 1

    [[ -d "$XDG_STATE_HOME/agents/orchestrate/efforts/archive" ]] || return 1
    [[ -d "$XDG_STATE_HOME/agents/orchestrate/worktrees" ]] || return 1
    [[ -d "$XDG_STATE_HOME/agents/orchestrate/scratch" ]] || return 1
    [[ ! -e "$HOME/.claude/state/orchestrate" ]] || return 1

    # Idempotent second run
    bash "$install_sh" || return 1
}

test_install_when_claude_agents_was_symlink_migrates_to_directory() {
    mkdir -p "$case_dir/old-agents" "$HOME/.claude"
    ln -s "$case_dir/old-agents" "$HOME/.claude/agents"
    ln -s "$case_dir/old-agents" "$HOME/.claude/skills"

    bash "$install_sh" || return 1

    [[ -d "$HOME/.claude/agents" && ! -L "$HOME/.claude/agents" ]] || return 1
    [[ -d "$HOME/.claude/skills" && ! -L "$HOME/.claude/skills" ]] || return 1
    [[ -f "$HOME/.claude/agents/implementer.md" ]] || return 1
    [[ ! -e "$case_dir/old-agents/implementer.md" ]] || return 1
}

test_install_when_rendered_file_hand_edited_preserves_edits() {
    mkdir -p "$HOME/.claude/agents" "$HOME/.codex"
    printf '%s\n' "custom hand-edited agent" > "$HOME/.claude/agents/implementer.md"
    printf '%s\n' "custom hand-edited codex" > "$HOME/.codex/AGENTS.md"

    bash "$install_sh" || return 1

    [[ "$(cat "$HOME/.claude/agents/implementer.md")" == "custom hand-edited agent" ]] || return 1
    [[ "$(cat "$HOME/.codex/AGENTS.md")" == "custom hand-edited codex" ]] || return 1
    [[ -f "$HOME/.claude/agents/python-reviewer.md" ]] || return 1
}

test_compact_hook_when_invoked_in_worktree_subdir_injects_active_and_paused_efforts() {
    bash "$install_sh" || return 1
    git -C "$case_dir/core" worktree add -q -b feat/wt2 "$case_dir/core_wt2"

    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    bash "$state_sh" set effort-a "$case_dir/core" >/dev/null
    printf '%s\n' "Effort A body line" > "$state_root/efforts/effort-a.md"
    printf '%s\n' "Effort B body line" > "$state_root/efforts/effort-b.md"

    local out_main
    out_main="$(run_compact "$case_dir/core/service/api")" || return 1
    grep -qF "Orchestrator state for effort effort-a" <<< "$out_main" || return 1
    grep -qF "Effort A body line" <<< "$out_main" || return 1
    grep -qF "Paused orchestrate efforts (resume with /orchestrate resume <slug>): effort-b" <<< "$out_main" || return 1

    # From sibling worktree with its own active effort, effort-b is paused but effort-a is active elsewhere
    bash "$state_sh" set effort-c "$case_dir/core_wt2" >/dev/null
    printf '%s\n' "Effort C body line" > "$state_root/efforts/effort-c.md"

    local out_wt2
    out_wt2="$(run_compact "$case_dir/core_wt2")" || return 1
    grep -qF "Effort C body line" <<< "$out_wt2" || return 1
    grep -qF "Paused orchestrate efforts (resume with /orchestrate resume <slug>): effort-b" <<< "$out_wt2" || return 1
    if grep -qF "effort-a" <<< "$out_wt2"; then
        echo "Did not expect effort-a in sibling worktree output: $out_wt2"
        return 1
    fi
}

test_compact_hook_when_other_worktree_deleted_treats_its_effort_as_paused() {
    bash "$install_sh" || return 1
    git -C "$case_dir/core" worktree add -q -b feat/wt2 "$case_dir/core_wt2"

    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    bash "$state_sh" set effort-main "$case_dir/core" >/dev/null
    bash "$state_sh" set effort-gone "$case_dir/core_wt2" >/dev/null
    printf '%s\n' "Main body" > "$state_root/efforts/effort-main.md"
    printf '%s\n' "Gone body" > "$state_root/efforts/effort-gone.md"

    local before_rm
    before_rm="$(run_compact "$case_dir/core")" || return 1
    if grep -qF "Paused orchestrate efforts" <<< "$before_rm"; then
        echo "Unexpected paused line while worktree exists: $before_rm"
        return 1
    fi

    rm -rf "$case_dir/core_wt2"

    local after_rm
    after_rm="$(run_compact "$case_dir/core")" || return 1
    grep -qF "Paused orchestrate efforts (resume with /orchestrate resume <slug>): effort-gone" <<< "$after_rm" || return 1
}

test_archive_when_effort_finished_moves_to_dated_archive_and_clears_pointer() {
    bash "$install_sh" || return 1
    git -C "$case_dir/core" worktree add -q -b feat/wt2 "$case_dir/core_wt2"

    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    bash "$state_sh" set done-effort "$case_dir/core" >/dev/null
    bash "$state_sh" set other-effort "$case_dir/core_wt2" >/dev/null
    printf '%s\n' "Finished effort notes" > "$state_root/efforts/done-effort.md"
    printf '%s\n' "Other effort notes" > "$state_root/efforts/other-effort.md"

    local archived_path
    archived_path="$(bash "$state_sh" archive done-effort 2026-12-08)" || return 1
    [[ "$archived_path" == "$state_root/efforts/archive/2026-12-08_done-effort.md" ]] || return 1
    [[ -f "$state_root/efforts/archive/2026-12-08_done-effort.md" ]] || return 1
    [[ ! -e "$state_root/efforts/done-effort.md" ]] || return 1
    [[ "$(cat "$archived_path")" == "Finished effort notes" ]] || return 1

    local out_cleared
    out_cleared="$(run_compact "$case_dir/core")" || return 1
    [[ -z "$out_cleared" ]] || { echo "Expected empty output after archive, got: $out_cleared"; return 1; }

    local out_other
    out_other="$(run_compact "$case_dir/core_wt2")" || return 1
    if grep -qF "done-effort" <<< "$out_other"; then
        echo "Archived effort should not appear in paused list: $out_other"
        return 1
    fi
}

test_compact_hook_when_legacy_claude_pointer_exists_falls_back_cleanly() {
    bash "$install_sh" || return 1

    local legacy_dir="$HOME/.claude/state/orchestrate"
    mkdir -p "$legacy_dir/efforts"
    local wt legacy_ptr
    wt="$(cd "$case_dir/core" && pwd -P)"
    legacy_ptr="$legacy_dir/$(printf '%s' "$wt" | tr '/' '-').md"
    [[ "$(basename "$legacy_ptr")" == -* ]] || { echo "Expected leading-dash filename, got $legacy_ptr"; return 1; }

    printf '%s\n' "Legacy active effort body" > "$legacy_dir/efforts/legacy-slug.md"
    printf '%s\n' "Legacy paused effort body" > "$legacy_dir/efforts/legacy-paused.md"
    printf '%s\n' "active: legacy-slug" > "$legacy_ptr"
    printf '%s\n' "active: unrelated" > "$legacy_dir/-another-dash-pointer.md"

    jq -nc --arg cwd "$case_dir/core/service/api" '{cwd: $cwd}' | bash "$compact_sh" > "$case_dir/stdout1" 2> "$case_dir/stderr1" || return 1
    [[ ! -s "$case_dir/stderr1" ]] || { cat "$case_dir/stderr1"; return 1; }
    grep -qF "Orchestrator state for effort legacy-slug" "$case_dir/stdout1" || return 1
    grep -qF "Legacy active effort body" "$case_dir/stdout1" || return 1
    grep -qF "Paused orchestrate efforts (resume with /orchestrate resume <slug>): legacy-paused" "$case_dir/stdout1" || return 1

    # Inline legacy file (not starting with "active: ")
    printf '%s\n' "# Inline legacy state" "Unit 1: merged" > "$legacy_ptr"
    jq -nc --arg cwd "$case_dir/core" '{cwd: $cwd}' | bash "$compact_sh" > "$case_dir/stdout2" 2> "$case_dir/stderr2" || return 1
    [[ ! -s "$case_dir/stderr2" ]] || { cat "$case_dir/stderr2"; return 1; }
    grep -qF "Orchestrator state for this session" "$case_dir/stdout2" || return 1
    grep -qF "# Inline legacy state" "$case_dir/stdout2" || return 1
}

test_state_when_invalid_slug_raises_error() {
    ! bash "$state_sh" set "../escape" "$case_dir/core" 2>/dev/null || return 1
    ! bash "$state_sh" set "-leading-dash" "$case_dir/core" 2>/dev/null || return 1
    ! bash "$state_sh" scratch-dir "UpperCase" 2>/dev/null || return 1
}

test_state_when_dot_or_dash_worktree_returns_safe_pointer_name() {
    mkdir -p "$case_dir/-dash.dir" "$case_dir/.dotdir"
    local p1 p2 b1 b2
    p1="$(bash "$state_sh" pointer-path "$case_dir/-dash.dir")" || return 1
    p2="$(bash "$state_sh" pointer-path "$case_dir/.dotdir")" || return 1
    b1="$(basename "$p1")"
    b2="$(basename "$p2")"
    [[ "$b1" != -* && "$b1" != .* && "$b1" == dash.dir__* ]] || { echo "Unsafe pointer name: $b1"; return 1; }
    [[ "$b2" != -* && "$b2" != .* && "$b2" == dotdir__* ]] || { echo "Unsafe pointer name: $b2"; return 1; }
}

test_state_when_scratch_and_clear_called_manages_lifecycle() {
    local scratch
    scratch="$(bash "$state_sh" scratch-dir unit-test)" || return 1
    [[ -d "$scratch" && "$scratch" == "$XDG_STATE_HOME/agents/orchestrate/scratch/unit-test" ]] || return 1

    bash "$state_sh" set unit-test "$case_dir/core" >/dev/null || return 1
    [[ "$(bash "$state_sh" active "$case_dir/core/service/api")" == "unit-test" ]] || return 1

    bash "$state_sh" clear "$case_dir/core/service/api" || return 1
    [[ -z "$(bash "$state_sh" active "$case_dir/core")" ]] || return 1
}

test_set_when_legacy_pointer_exists_retires_superseded_pointer() {
    bash "$install_sh" || return 1

    local legacy_dir="$HOME/.claude/state/orchestrate"
    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    mkdir -p "$legacy_dir/efforts"
    local wt legacy_ptr
    wt="$(cd "$case_dir/core" && pwd -P)"
    legacy_ptr="$legacy_dir/$(printf '%s' "$wt" | tr '/' '-').md"

    printf '%s\n' "Old effort body" > "$legacy_dir/efforts/old-slug.md"
    printf '%s\n' "active: old-slug" > "$legacy_ptr"

    bash "$state_sh" set new-slug "$case_dir/core" >/dev/null || return 1
    printf '%s\n' "New effort body" > "$state_root/efforts/new-slug.md"

    [[ ! -e "$legacy_ptr" ]] || { echo "Expected legacy pointer to be retired: $legacy_ptr"; return 1; }

    local out_switched
    out_switched="$(run_compact "$case_dir/core")" || return 1
    grep -qF "Orchestrator state for effort new-slug" <<< "$out_switched" || return 1
    grep -qF "Paused orchestrate efforts (resume with /orchestrate resume <slug>): old-slug" <<< "$out_switched" || return 1

    bash "$state_sh" archive new-slug 2026-12-08 >/dev/null || return 1
    [[ -z "$(bash "$state_sh" active "$case_dir/core")" ]] || return 1

    # Non-pointer inline legacy files are preserved if set is called
    printf '%s\n' "# Inline state file" > "$legacy_ptr"
    bash "$state_sh" set another-slug "$case_dir/core" >/dev/null || return 1
    [[ -f "$legacy_ptr" ]] || { echo "Expected inline legacy file to be preserved"; return 1; }
}

test_archive_when_missing_or_existing_archive_raises_error() {
    ! bash "$state_sh" archive nonexistent-slug 2026-12-08 2>/dev/null || return 1

    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    mkdir -p "$state_root/efforts/archive"
    printf '%s\n' "v1" > "$state_root/efforts/dup-slug.md"
    printf '%s\n' "existing" > "$state_root/efforts/archive/2026-12-08_dup-slug.md"
    ! bash "$state_sh" archive dup-slug 2026-12-08 2>/dev/null || return 1
    [[ -f "$state_root/efforts/dup-slug.md" ]] || return 1
}

check test_install_when_clean_home_creates_expected_links_and_rendered_files
check test_install_when_claude_agents_was_symlink_migrates_to_directory
check test_install_when_rendered_file_hand_edited_preserves_edits
check test_compact_hook_when_invoked_in_worktree_subdir_injects_active_and_paused_efforts
check test_compact_hook_when_other_worktree_deleted_treats_its_effort_as_paused
check test_archive_when_effort_finished_moves_to_dated_archive_and_clears_pointer
check test_compact_hook_when_legacy_claude_pointer_exists_falls_back_cleanly
check test_state_when_invalid_slug_raises_error
check test_state_when_dot_or_dash_worktree_returns_safe_pointer_name
check test_state_when_scratch_and_clear_called_manages_lifecycle
check test_set_when_legacy_pointer_exists_retires_superseded_pointer
check test_archive_when_missing_or_existing_archive_raises_error

if [[ $failed == 0 ]]; then
    rm -rf "$suite"
    printf '%s passed, %s failed\n' "$passed" "$failed"
else
    printf '%s passed, %s failed; fixtures: %s\n' "$passed" "$failed" "$suite"
fi
[[ $failed == 0 ]]
