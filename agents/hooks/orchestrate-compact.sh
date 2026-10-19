#!/usr/bin/env bash
# SessionStart hook (matcher: compact|resume). Re-injects the orchestrate skill's active effort for
# this working directory so the orchestrator role survives context compaction.
#
# Layout under ~/.claude/state/orchestrate:
#   efforts/<slug>.md         one state file per effort
#   $(pwd | tr / -).md        pointer, one line: "active: <slug>"
# A pointer-path file whose first line is not a pointer is a legacy state file and is injected as is.
set -euo pipefail
input=$(cat)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
[ -n "$cwd" ] || exit 0
root="$HOME/.claude/state/orchestrate"
pointer="$root/$(printf '%s' "$cwd" | tr '/' '-').md"
[ -f "$pointer" ] || exit 0

first=$(head -n 1 "$pointer")
if [[ "$first" != "active: "* ]]; then
  printf 'Orchestrator state for this session (from the orchestrate skill). You are the design owner and orchestrator; delegate implementation to workers per ~/.claude/skills/orchestrate/SKILL.md. Delete %s if this effort is finished.\n\n' "$pointer"
  cat "$pointer"
  exit 0
fi

slug=${first#active: }
slug=${slug%%[[:space:]]*}
effort="$root/efforts/$slug.md"
if [ -f "$effort" ]; then
  printf 'Orchestrator state for effort %s (from the orchestrate skill). You are the design owner and orchestrator; delegate implementation to workers per ~/.claude/skills/orchestrate/SKILL.md. State file: %s. Pointer: %s. When this effort is finished, delete the state file and the pointer.\n\n' "$slug" "$effort" "$pointer"
  cat "$effort"
else
  printf 'Orchestrate pointer %s names effort %s, but %s is missing. Ask the user whether to resume another effort or remove the pointer.\n' "$pointer" "$slug" "$effort"
fi

# Paused means no pointer in any worktree references the effort.
paused=""
for f in "$root"/efforts/*.md; do
  [ -f "$f" ] || continue
  other=$(basename "$f" .md)
  [ "$other" != "$slug" ] || continue
  if grep -qsx "active: $other[[:space:]]*" "$root"/*.md; then
    continue
  fi
  paused="${paused:+$paused, }$other"
done
if [ -n "$paused" ]; then
  printf '\nPaused orchestrate efforts (resume with /orchestrate resume <slug>): %s\n' "$paused"
fi
