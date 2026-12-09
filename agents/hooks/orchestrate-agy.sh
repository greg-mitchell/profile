#!/usr/bin/env bash
# PreInvocation hook for Antigravity (`agy`). Injects the orchestrate skill's active effort for this
# worktree once at session start and once after each compaction checkpoint.
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

noop() {
    printf '{}\n'
    exit 0
}

input="$(cat)"
if [[ -z "$input" ]]; then
    noop
fi

cwd="$(printf '%s' "$input" | jq -r '((.cwd | if . == "" then null else . end) // .workspacePaths[0]) // empty' 2>/dev/null || true)"
transcript="$(printf '%s' "$input" | jq -r '.transcriptPath // empty' 2>/dev/null || true)"
artifact_dir="$(printf '%s' "$input" | jq -r '.artifactDirectoryPath // empty' 2>/dev/null || true)"

if [[ -z "$cwd" || ! -d "$cwd" ]]; then
    noop
fi

# Global PreInvocation hooks also fire inside spawned subagents, whose transcripts start with a
# SYSTEM_MESSAGE and contain no USER_EXPLICIT turn. Skip them so workers are not told to orchestrate.
if [[ -n "$transcript" && -f "$transcript" ]]; then
    if ! grep -qm1 '"source":"USER_EXPLICIT"' "$transcript"; then
        noop
    fi
fi

active_id="$("$here/orchestrate-state.sh" active "$cwd")"
if [[ -z "$active_id" ]]; then
    noop
fi

checkpoints=0
if [[ -n "$transcript" && -f "$transcript" ]]; then
    checkpoints="$(grep -c '"type":"CHECKPOINT"' "$transcript" || true)"
    checkpoints="${checkpoints:-0}"
fi

stamp="${active_id}@${checkpoints}"
if [[ -n "$artifact_dir" && -f "$artifact_dir/scratch/.orchestrate-stamp" ]]; then
    if [[ "$(cat "$artifact_dir/scratch/.orchestrate-stamp")" == "$stamp" ]]; then
        noop
    fi
fi

context="$("$here/orchestrate-state.sh" render-context "$cwd")"
if [[ -z "$context" ]]; then
    noop
fi

if [[ -n "$artifact_dir" ]]; then
    mkdir -p "$artifact_dir/scratch"
    printf '%s\n' "$stamp" > "$artifact_dir/scratch/.orchestrate-stamp"
fi

jq -Rn --arg msg "$context" '{injectSteps: [{systemMessage: {systemMessage: $msg}}]}'
