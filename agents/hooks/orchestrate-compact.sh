#!/usr/bin/env bash
# SessionStart hook (matcher: compact|resume). Re-injects the orchestrate skill's active effort for
# this working directory so the orchestrator role survives context compaction.
set -euo pipefail
input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
[[ -n "$cwd" && -d "$cwd" ]] || exit 0
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/orchestrate-state.sh" render-context "$cwd"
