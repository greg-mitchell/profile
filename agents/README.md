# Agent config

Shared configuration for Claude Code, Codex, and Antigravity (`agy`). `./install.sh` symlinks and
renders it into place; `./install-third-party.sh` installs skills from their upstream sources (via
`gh skill` and tool CLIs, not vendored here).

| Path | Claude Code | Codex | Antigravity (`agy`) |
| --- | --- | --- | --- |
| `guidance/shared.md` | imported by `claude/CLAUDE.md` (`~/.claude/CLAUDE.md`) | rendered into `~/.codex/AGENTS.md` | imported by `agy/AGENTS.md` (`~/.gemini/AGENTS.md`) |
| `guidance/{claude,codex,agy}.md` | `guidance/claude.md` via `claude/CLAUDE.md` | `guidance/codex.md` rendered into `~/.codex/AGENTS.md` | `guidance/agy.md` via `agy/AGENTS.md` |
| `skills/<name>/SKILL.md` | `~/.claude/skills/<name>` | `~/.codex/skills/<name>` | `~/.gemini/config/skills/<name>` |
| `subagents/*.md` | rendered into `~/.claude/agents/` | no equivalent; delegate the matching skill | rendered into `~/.gemini/config/agents/` |
| `hooks/*.sh` | `~/.claude/hooks`, wired in `settings.json` | not wired | `~/.gemini/config/hooks`, wired in `agy/hooks.json` (`~/.gemini/config/hooks.json`) |
| `orgs/orion-medicines/` | `settings.json` via `claude.fish` | `branch-policy.gitconfig` | `agy-settings.json` via `agy.fish`; `agy-worktree-policy.md` (`~/.gemini/config/rules/orion-worktrees.md`) |
| `settings.json`, `statusline.sh` | `~/.claude/` | n/a | n/a |

Org-specific pieces live in `orgs/<org>/`: `settings.json` and `agy-settings.json` permission
overlays passed via `claude.fish` and `agy.fish` inside that org's checkout (linked to
`~/.config/fish/functions/`), `agy-worktree-policy.md` (linked to `~/.gemini/config/rules/`), and
`branch-policy.gitconfig` that a clone includes to configure `scripts/branch-policy-pre-push.sh`.

Repo-specific conventions live in each repo's `AGENTS.md` and docs, never here. Cross-repo
defaults go in `guidance/shared.md`; anything only one harness needs goes in `guidance/*.md`.
Claude Code and Antigravity import guidance files directly; Codex cannot import, so `install.sh`
renders its file (re-run after editing guidance).

## Skills

- `orchestrate`: design owner and PR orchestrator for multi-PR efforts. Workers implement; the
  reviewer subagents gate; every unit ships as a draft PR. Effort state in
  `~/.local/state/agents/orchestrate/` (managed by `hooks/orchestrate-state.sh`) survives
  compaction through `hooks/orchestrate-compact.sh` (Claude Code) and `hooks/orchestrate-agy.sh`
  (Antigravity).
Third-party, installed by `install-third-party.sh` (via `gh skill` and tool CLIs) into skill
directories across harnesses: `gh-stack` (github/gh-stack) and `confluence` (from confluence-cli).

## Subagents

Rendered from `subagents/*.md` by `install.sh` into `~/.claude/agents/` and
`~/.gemini/config/agents/` with harness-specific frontmatter:

- `implementer`: scoped worker for multi-file briefs.
- `python-reviewer`, `typescript-reviewer`: independent diff review against repo docs; findings gate
  the draft PR.
- `plan-reviewer`: reviews a plan or PR breakdown before the user sees it.
- `prompt-specialist`: writes and reviews agent instructions (CLAUDE.md, rules, skills, agents).

The reviewer roles began as [BonJarber/claude-config](https://github.com/BonJarber/claude-config)
(MIT) and were rewritten for current models: one-line descriptions, repo docs as the standard,
no emphasis markers.
