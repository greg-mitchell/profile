#!/usr/bin/env bash
# SessionStart hook (matcher: compact|resume). Re-injects the orchestrate skill's state file for
# this working directory so the orchestrator role survives context compaction.
set -euo pipefail
input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
[ -n "$cwd" ] || exit 0
state="$HOME/.claude/state/orchestrate/$(printf '%s' "$cwd" | tr '/' '-').md"
[ -f "$state" ] || exit 0
printf 'Orchestrator state for this session (from the orchestrate skill). You are the design owner and orchestrator; delegate implementation to workers per ~/.claude/skills/orchestrate/SKILL.md. Delete %s if this effort is finished.\n\n' "$state"
cat "$state"
