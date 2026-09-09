# Claude Code

- Prefer surgical edits over whole-file rewrites when the result is the same.
- Custom agents: `python-reviewer` and `plan-reviewer` gate work; `implementer` is the mid-tier
  worker; `prompt-specialist` for prompt and config changes. They load the CLAUDE.md chain and
  unconditional `.claude/rules`, not path-scoped rules or memory (verified 2026-09-09).
- The `orchestrate` skill writes `~/.claude/state/orchestrate/<cwd>.md`; a SessionStart hook
  re-injects it after compaction.
