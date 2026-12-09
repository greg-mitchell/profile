#!/usr/bin/env bash
set -u

profile_root="$(cd "$(dirname "$0")/.." && pwd)"
state_sh="$profile_root/agents/hooks/orchestrate-state.sh"
compact_sh="$profile_root/agents/hooks/orchestrate-compact.sh"
agy_hook_sh="$profile_root/agents/hooks/orchestrate-agy.sh"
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
    mkdir -p "$HOME/.claude/agents" "$HOME/.gemini/config/agents" "$HOME/.codex"
    printf '%s\n' "custom hand-edited agent" > "$HOME/.claude/agents/implementer.md"
    printf '%s\n' "custom hand-edited agy agent" > "$HOME/.gemini/config/agents/implementer.md"
    printf '%s\n' "custom hand-edited codex" > "$HOME/.codex/AGENTS.md"

    bash "$install_sh" || return 1

    [[ "$(cat "$HOME/.claude/agents/implementer.md")" == "custom hand-edited agent" ]] || return 1
    [[ "$(cat "$HOME/.gemini/config/agents/implementer.md")" == "custom hand-edited agy agent" ]] || return 1
    [[ "$(cat "$HOME/.codex/AGENTS.md")" == "custom hand-edited codex" ]] || return 1
    [[ -f "$HOME/.claude/agents/python-reviewer.md" ]] || return 1
    [[ -f "$HOME/.gemini/config/agents/python-reviewer.md" ]] || return 1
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

frontmatter_json() {
    local file="$1"
    (
        set -o pipefail
        awk '
            NR == 1 { if ($0 != "---") exit 2; in_fm = 1; next }
            in_fm && $0 == "---" { found_end = 1; exit 0 }
            in_fm { print }
            END { if (!found_end) exit 3 }
        ' "$file" | ruby -ryaml -rjson -e 'data = YAML.safe_load(STDIN.read); abort("empty frontmatter") unless data.is_a?(Hash); puts JSON.generate(data)'
    )
}

expand_agy_includes() {
    local file="$1" line rel target inc_re='^@\[[^]]+\]\(~/(.*)\)$'
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ $inc_re ]]; then
            rel="${BASH_REMATCH[1]}"
            target="$HOME/$rel"
            [[ -f "$target" ]] || { echo "Missing include target: $target" >&2; return 1; }
            cat "$target"
        elif [[ "$line" == "@["* ]]; then
            echo "Unresolved include syntax: $line" >&2
            return 1
        else
            printf '%s\n' "$line"
        fi
    done < "$file"
}

test_install_when_agy_configured_validates_rules_agents_and_includes() {
    bash "$install_sh" || return 1

    [[ -L "$HOME/.gemini/AGENTS.md" && -f "$HOME/.gemini/AGENTS.md" ]] || return 1
    [[ -L "$HOME/.gemini/config/rules/orion-worktrees.md" && -f "$HOME/.gemini/config/rules/orion-worktrees.md" ]] || return 1
    [[ -L "$HOME/.gemini/config/hooks" && -d "$HOME/.gemini/config/hooks" ]] || return 1
    [[ -L "$HOME/.gemini/config/hooks.json" && -f "$HOME/.gemini/config/hooks.json" ]] || return 1
    [[ -L "$HOME/.gemini/config/skills/orchestrate" && -f "$HOME/.gemini/config/skills/orchestrate/SKILL.md" ]] || return 1
    [[ -L "$HOME/.config/fish/functions/agy.fish" && -f "$HOME/.config/fish/functions/agy.fish" ]] || return 1

    # Validate rule YAML frontmatter (and ensure unclosed frontmatter is rejected)
    printf '%s\n' "---" "trigger: model_decision" "description: unclosed" > "$case_dir/unclosed-fm.md"
    ! frontmatter_json "$case_dir/unclosed-fm.md" >/dev/null 2>&1 || {
        echo "Expected frontmatter_json to reject unclosed frontmatter"
        return 1
    }

    local rule_fm
    rule_fm="$(frontmatter_json "$HOME/.gemini/config/rules/orion-worktrees.md")" || return 1
    jq -e '
        (.trigger | IN("always_on", "model_decision", "glob", "manual")) and
        (.description | type == "string" and length > 0)
    ' <<< "$rule_fm" >/dev/null || { echo "Invalid rule frontmatter: $rule_fm"; return 1; }

    # Seed temp $HOME/projects/... and expand @[...](~/...) includes (< 24000 bytes)
    mkdir -p "$HOME/projects/greg-mitchell" "$HOME/projects/OrionMedicine"
    ln -s "$profile_root" "$HOME/projects/greg-mitchell/profile"
    printf '%s\n' "# Local Core Worktree Policy" "Use greg/<component>/<topic> and park/wt0-wt3." > "$HOME/projects/OrionMedicine/AGENTS.md"

    local exp_global exp_rule bytes_global bytes_rule
    exp_global="$(expand_agy_includes "$HOME/.gemini/AGENTS.md")" || return 1
    grep -qF "# Working defaults" <<< "$exp_global" || return 1
    grep -qF "# Antigravity" <<< "$exp_global" || return 1
    bytes_global="$(printf '%s' "$exp_global" | wc -c | tr -d ' ')"
    [[ "$bytes_global" -gt 0 && "$bytes_global" -lt 24000 ]] || { echo "Unexpected global AGENTS.md expanded size: $bytes_global"; return 1; }

    exp_rule="$(expand_agy_includes "$HOME/.gemini/config/rules/orion-worktrees.md")" || return 1
    grep -qF "# Local Core Worktree Policy" <<< "$exp_rule" || return 1
    bytes_rule="$(printf '%s' "$exp_rule" | wc -c | tr -d ' ')"
    [[ "$bytes_rule" -gt 0 && "$bytes_rule" -lt 24000 ]] || { echo "Unexpected rule expanded size: $bytes_rule"; return 1; }

    # Validate hooks.json and executable command target
    jq -e '.orchestrate.PreInvocation | type == "array" and length > 0' "$HOME/.gemini/config/hooks.json" >/dev/null || return 1
    local raw_cmd cmd_path
    while IFS= read -r raw_cmd; do
        cmd_path="${raw_cmd/#\~\//$HOME/}"
        [[ -x "$cmd_path" ]] || { echo "Hook command is not executable: $cmd_path (from $raw_cmd)"; return 1; }
    done < <(jq -r '.orchestrate.PreInvocation[].command' "$HOME/.gemini/config/hooks.json")

    # Validate rendered Antigravity subagents and strict tool allowlists
    local name f fm
    for name in implementer python-reviewer typescript-reviewer plan-reviewer prompt-specialist; do
        f="$HOME/.gemini/config/agents/$name.md"
        [[ -f "$f" ]] || { echo "Missing rendered agent: $f"; return 1; }
        fm="$(frontmatter_json "$f")" || { echo "Invalid YAML frontmatter in $f"; return 1; }
        jq -e --arg expected_name "$name" '
            .name == $expected_name and
            (.description | type == "string" and length > 0) and
            .subagent == true and
            .mainAgent == false and
            .commandExecutionPolicy == "auto" and
            .model == "inherit" and
            (.tools | type == "array" and length > 0) and
            ([.tools[] | IN(
                "read_file", "edit_file", "write_file", "run_command", "manage_task",
                "send_message", "search_web", "schedule", "ask_question", "generate_image"
            )] | all)
        ' <<< "$fm" >/dev/null || { echo "Agent schema check failed for $name: $fm"; return 1; }

        case "$name" in
            python-reviewer|typescript-reviewer|plan-reviewer)
                jq -e '([.tools[] | IN("edit_file", "write_file", "invoke_subagent")] | any) | not' <<< "$fm" >/dev/null || {
                    echo "Reviewer $name must be read-only and non-delegating: $fm"
                    return 1
                }
                ;;
            implementer|prompt-specialist)
                jq -e '
                    (.tools | index("edit_file") != null) and
                    (.tools | index("write_file") != null) and
                    ((.tools | index("invoke_subagent")) == null)
                ' <<< "$fm" >/dev/null || {
                    echo "Writer $name missing write tools or has invoke_subagent: $fm"
                    return 1
                }
                ;;
        esac
    done
}

test_agy_hook_when_main_session_compacts_injects_once_per_checkpoint_epoch() {
    bash "$install_sh" || return 1

    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    bash "$state_sh" set effort-agy "$case_dir/core" >/dev/null || return 1
    printf '%s\n' "Effort agy active body" > "$state_root/efforts/effort-agy.md"
    printf '%s\n' "Paused effort body" > "$state_root/efforts/effort-paused.md"

    local transcript="$case_dir/transcript.jsonl"
    local artifact_dir="$case_dir/artifacts"
    printf '%s\n' '{"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","content":"orchestrate this"}' > "$transcript"

    # Turn 0: injects PreInvocationHookResult JSON once and writes stamp
    local out0
    out0="$(
        jq -nc --arg cwd "$case_dir/core/service/api" --arg tr "$transcript" --arg ad "$artifact_dir" \
            '{cwd: $cwd, transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 0}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '
        keys == ["injectSteps"] and
        (.injectSteps | length == 1) and
        (.injectSteps[0] | keys == ["systemMessage"]) and
        (.injectSteps[0].systemMessage | keys == ["systemMessage"])
    ' <<< "$out0" >/dev/null || { echo "Unexpected JSON shape on turn 0: $out0"; return 1; }
    local msg0
    msg0="$(jq -r '.injectSteps[0].systemMessage.systemMessage' <<< "$out0")"
    grep -qF "Orchestrator state for effort effort-agy" <<< "$msg0" || return 1
    grep -qF "Effort agy active body" <<< "$msg0" || return 1
    grep -qF "Paused orchestrate efforts (resume with /orchestrate resume <slug>): effort-paused" <<< "$msg0" || return 1
    [[ "$(cat "$artifact_dir/scratch/.orchestrate-stamp")" == "effort-agy@0" ]] || return 1

    # Turn 1 (same checkpoint epoch, also exercising workspacePaths[0] fallback): deduplicated -> {}
    local out1
    out1="$(
        jq -nc --arg wp "$case_dir/core" --arg tr "$transcript" --arg ad "$artifact_dir" \
            '{cwd: "", workspacePaths: [$wp], transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 1}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '. == {}' <<< "$out1" >/dev/null || { echo "Expected {} on turn 1, got: $out1"; return 1; }

    # Mid-turn compaction checkpoint (invocationNum: 4 > 0): re-injects once
    printf '%s\n' '{"step_index":4,"source":"SYSTEM","type":"CHECKPOINT","content":"compacted summary"}' >> "$transcript"
    local out_compact
    out_compact="$(
        jq -nc --arg cwd "$case_dir/core" --arg tr "$transcript" --arg ad "$artifact_dir" \
            '{cwd: $cwd, transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 4}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '.injectSteps[0].systemMessage.systemMessage | contains("Effort agy active body")' <<< "$out_compact" >/dev/null || {
        echo "Expected re-injection after CHECKPOINT, got: $out_compact"
        return 1
    }
    [[ "$(cat "$artifact_dir/scratch/.orchestrate-stamp")" == "effort-agy@1" ]] || return 1

    local out_post_compact
    out_post_compact="$(
        jq -nc --arg cwd "$case_dir/core" --arg tr "$transcript" --arg ad "$artifact_dir" \
            '{cwd: $cwd, transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 5}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '. == {}' <<< "$out_post_compact" >/dev/null || { echo "Expected {} after checkpoint stamp, got: $out_post_compact"; return 1; }

    # Switching efforts via orchestrate-state.sh set re-injects once in same checkpoint epoch
    printf '%s\n' "Second effort body" > "$state_root/efforts/effort-agy-2.md"
    bash "$state_sh" set effort-agy-2 "$case_dir/core" >/dev/null || return 1
    local out_switched
    out_switched="$(
        jq -nc --arg cwd "$case_dir/core" --arg tr "$transcript" --arg ad "$artifact_dir" \
            '{cwd: $cwd, transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 6}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '.injectSteps[0].systemMessage.systemMessage | contains("Second effort body")' <<< "$out_switched" >/dev/null || {
        echo "Expected re-injection on effort switch, got: $out_switched"
        return 1
    }
    [[ "$(cat "$artifact_dir/scratch/.orchestrate-stamp")" == "effort-agy-2@1" ]] || return 1

    local out_switched_again
    out_switched_again="$(
        jq -nc --arg cwd "$case_dir/core" --arg tr "$transcript" --arg ad "$artifact_dir" \
            '{cwd: $cwd, transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 7}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '. == {}' <<< "$out_switched_again" >/dev/null || return 1
}

test_agy_hook_when_subagent_transcript_skips_injection() {
    bash "$install_sh" || return 1

    local state_root="$XDG_STATE_HOME/agents/orchestrate"
    bash "$state_sh" set effort-sub "$case_dir/core" >/dev/null || return 1
    printf '%s\n' "Parent effort body" > "$state_root/efforts/effort-sub.md"

    local sub_transcript="$case_dir/subagent-transcript.jsonl"
    local sub_artifacts="$case_dir/sub-artifacts"
    printf '%s\n' '{"step_index":0,"source":"SYSTEM","type":"SYSTEM_MESSAGE","content":"[Message] timestamp=2026-12-08T23:38:48Z sender=parent-uuid priority=MESSAGE_PRIORITY_HIGH content=Implement brief"}' > "$sub_transcript"

    local out
    out="$(
        jq -nc --arg cwd "$case_dir/core" --arg tr "$sub_transcript" --arg ad "$sub_artifacts" \
            '{cwd: $cwd, transcriptPath: $tr, artifactDirectoryPath: $ad, invocationNum: 0}' \
        | bash "$agy_hook_sh"
    )" || return 1
    jq -e '. == {}' <<< "$out" >/dev/null || { echo "Expected {} for subagent session, got: $out"; return 1; }
    [[ ! -e "$sub_artifacts/scratch/.orchestrate-stamp" ]] || { echo "Subagent must not write .orchestrate-stamp"; return 1; }
}

test_agy_fish_when_inside_orion_checkout_unions_permissions() {
    bash "$install_sh" || return 1

    mkdir -p "$case_dir/bin" "$HOME/projects/OrionMedicine/core" "$HOME/.gemini/antigravity-cli"
    cat > "$case_dir/bin/agy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == "--settings" ]]; then
    settings="$2"
    shift 2
    jq -nc --argjson settings "$settings" --arg args "$*" '{has_settings: true, settings: $settings, args: $args}'
else
    jq -nc --arg args "$*" '{has_settings: false, args: $args}'
fi
EOF
    chmod +x "$case_dir/bin/agy"

    cat > "$HOME/.gemini/antigravity-cli/settings.json" <<'EOF'
{
  "gcp": {
    "project": "test"
  },
  "theme": "dark",
  "permissions": {
    "allow": [
      "command(uv)",
      "command(xaira job info)"
    ],
    "deny": [
      "command(rm -rf /)"
    ]
  }
}
EOF

    local out_orion
    out_orion="$(
        PATH="$case_dir/bin:$PATH" fish --no-config -c '
            source "$HOME/.config/fish/functions/agy.fish"
            cd "$HOME/projects/OrionMedicine/core"
            agy -p hello
        '
    )" || return 1

    jq -e '
        .has_settings == true and
        .args == "-p hello" and
        (.settings | keys == ["permissions"]) and
        ((.settings | has("gcp")) | not) and
        ((.settings | has("theme")) | not) and
        (.settings.permissions.allow | index("command(uv)") != null) and
        ([.settings.permissions.allow[] | select(. == "command(xaira job info)")] | length == 1) and
        (.settings.permissions.ask | index("command(xaira train submit)") != null) and
        (.settings.permissions.deny == ["command(rm -rf /)"])
    ' <<< "$out_orion" >/dev/null || { echo "Unexpected merged settings inside OrionMedicine: $out_orion"; return 1; }

    # Missing user settings.json still merges cleanly inside OrionMedicine
    rm -f "$HOME/.gemini/antigravity-cli/settings.json"
    local out_no_user
    out_no_user="$(
        PATH="$case_dir/bin:$PATH" fish --no-config -c '
            source "$HOME/.config/fish/functions/agy.fish"
            cd "$HOME/projects/OrionMedicine"
            agy --version
        '
    )" || return 1
    jq -e '
        .has_settings == true and
        .args == "--version" and
        (.settings.permissions.allow | index("command(xaira job info)") != null) and
        (.settings.permissions.ask | index("command(xaira train submit)") != null)
    ' <<< "$out_no_user" >/dev/null || { echo "Unexpected settings when user settings.json absent: $out_no_user"; return 1; }

    # Outside OrionMedicine: --settings is not passed
    local out_outside
    out_outside="$(
        PATH="$case_dir/bin:$PATH" fish --no-config -c '
            source "$HOME/.config/fish/functions/agy.fish"
            cd "'"$case_dir/core"'"
            agy -p hello
        '
    )" || return 1
    jq -e '.has_settings == false and .args == "-p hello"' <<< "$out_outside" >/dev/null || {
        echo "Expected no --settings outside OrionMedicine, got: $out_outside"
        return 1
    }
}

test_live_when_fish_and_agy_installed_validates_syntax_and_plugin_schema() {
    local shim_bin="$case_dir/shim-bin"
    local browser_guard="$case_dir/browser-opened"
    mkdir -p "$shim_bin"
    printf '#!/bin/sh\ntouch "%s"\nexit 0\n' "$browser_guard" > "$shim_bin/open"
    cp "$shim_bin/open" "$shim_bin/xdg-open"
    chmod +x "$shim_bin/open" "$shim_bin/xdg-open"
    export PATH="$shim_bin:$PATH"

    fish -n "$profile_root/agents/orgs/orion-medicines/agy.fish" || return 1
    fish -n "$profile_root/agents/orgs/orion-medicines/claude.fish" || return 1

    bash "$install_sh" || return 1

    if command -v agy >/dev/null 2>&1; then
        local plugin_dir="$case_dir/plugin"
        mkdir -p "$plugin_dir"
        printf '%s\n' '{"name":"profile-agy-check","version":"0.1.0","description":"Validate rendered Antigravity config"}' > "$plugin_dir/plugin.json"
        ln -s "$HOME/.gemini/config/agents"     "$plugin_dir/agents"
        ln -s "$HOME/.gemini/config/rules"      "$plugin_dir/rules"
        ln -s "$HOME/.gemini/config/skills"     "$plugin_dir/skills"
        ln -s "$HOME/.gemini/config/hooks.json" "$plugin_dir/hooks.json"

        local val_out
        val_out="$(agy plugin validate "$plugin_dir" --strict 2>&1)" || {
            echo "$val_out"
            return 1
        }
        grep -qF "skills 1 · agents 5 · rules 1 · hooks 1" <<< "$val_out" || {
            echo "Unexpected item counts in agy plugin validate output:"
            echo "$val_out"
            return 1
        }

        mkdir -p "$HOME/projects/OrionMedicine/core" "$HOME/.gemini/antigravity-cli"
        cat > "$HOME/.gemini/antigravity-cli/settings.json" <<'EOF'
{
  "gcp": {
    "project": "test"
  },
  "theme": "dark",
  "permissions": {
    "allow": [
      "command(uv)"
    ]
  }
}
EOF
        local live_agy_out
        live_agy_out="$(
            fish --no-config -c '
                source "$HOME/.config/fish/functions/agy.fish"
                cd "$HOME/projects/OrionMedicine/core"
                agy plugin list
            ' </dev/null 2>&1
        )" || {
            echo "$live_agy_out"
            return 1
        }
        [[ ! -e "$browser_guard" ]] || {
            echo "Live test unexpectedly attempted to open a browser"
            return 1
        }
    fi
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
check test_install_when_agy_configured_validates_rules_agents_and_includes
check test_agy_hook_when_main_session_compacts_injects_once_per_checkpoint_epoch
check test_agy_hook_when_subagent_transcript_skips_injection
check test_agy_fish_when_inside_orion_checkout_unions_permissions

if [[ "${1:-}" == "--live" ]]; then
    check test_live_when_fish_and_agy_installed_validates_syntax_and_plugin_schema
fi

if [[ $failed == 0 ]]; then
    rm -rf "$suite"
    printf '%s passed, %s failed\n' "$passed" "$failed"
else
    printf '%s passed, %s failed; fixtures: %s\n' "$passed" "$failed" "$suite"
fi
[[ $failed == 0 ]]
