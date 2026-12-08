# Claude Code

- Prefer surgical edits over whole-file rewrites when the result is the same.
- Custom agents: `python-reviewer` and `plan-reviewer` gate work; `implementer` is the mid-tier
  worker; `prompt-specialist` for prompt and config changes. They load the CLAUDE.md chain and
  unconditional `.claude/rules`, not path-scoped rules or memory (verified 2026-09-09).
- The `orchestrate` skill keeps one state file per effort in `~/.local/state/agents/orchestrate/efforts/`
  and a per-worktree pointer to the active one; a SessionStart hook re-injects the active effort after
  compaction.
