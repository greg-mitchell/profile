# Antigravity

- Custom subagents (`~/.gemini/config/agents/`): `python-reviewer`, `typescript-reviewer`, and
  `plan-reviewer` gate work (read-only); `implementer` is the scoped worker; `prompt-specialist`
  handles agent instructions and config. Spawn with `invoke_subagent` and keep `Model: "inherit"`
  because `"flash"` and `"pro"` resolve to Gemini 3.x rather than Gemini 4 Neon or Hydrogen; to pin
  `gemini-4-neon-*` or `gemini-4-hydrogen-*` per worker, use `/swarm` or `agy --model <id> -p`.
  Send follow-ups such as review fixes to the worker's `conversationId` via `send_message` so it
  retains context.
- Subagents load workspace `AGENTS.md` and `GEMINI.md` up to the `.git` repository root plus global
  `~/.gemini` rules, not directories above `.git` or parent conversation history.
- The `orchestrate` skill keeps effort state in `~/.local/state/agents/orchestrate/`; a
  `PreInvocation` hook (`~/.gemini/config/hooks.json`) injects the worktree's active effort at
  session start and after compaction checkpoints.
