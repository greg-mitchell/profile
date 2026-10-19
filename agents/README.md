# Agent config

Shared configuration for Claude Code and Codex. `./install.sh` symlinks it into place;
`./install-third-party.sh` installs skills from their upstream sources (not vendored here).

| Path | Claude Code | Codex |
| --- | --- | --- |
| `guidance/shared.md` | imported by `claude/CLAUDE.md` (linked to `~/.claude/CLAUDE.md`) | rendered into `~/.codex/AGENTS.md` |
| `guidance/claude.md`, `guidance/codex.md` | harness-specific additions, same mechanism | |
| `skills/<name>/SKILL.md` | `~/.claude/skills` | `~/.codex/skills/<name>` |
| `claude-agents/*.md` | `~/.claude/agents` | no equivalent; delegate the matching skill |
| `hooks/*.sh` | `~/.claude/hooks`, wired in `settings.json` | not wired |
| `settings.json`, `statusline.sh` | `~/.claude/` | n/a |

Org-specific pieces live in `orgs/<org>/`: a `settings.json` overlay (auto-mode allow/deny and
environment), a `claude.fish` wrapper that passes it with `--settings` inside that org's checkout
(linked to `~/.config/fish/functions/claude.fish`), and a `branch-policy.gitconfig` that a clone
includes to configure `scripts/branch-policy-pre-push.sh`.

Repo-specific conventions live in each repo's `AGENTS.md` and docs, never here. Cross-repo
defaults go in `guidance/shared.md`; anything only one harness needs goes in its own file. Codex
cannot import, so `install.sh` renders its file; re-run after editing guidance.

## Skills

- `orchestrate`: design owner and PR orchestrator for multi-PR efforts. Workers implement; the
  `python-reviewer` gates; every unit ships as a draft PR. State survives compaction through
  `hooks/orchestrate-compact.sh`.
Third-party, installed by `install-third-party.sh` into `~/.claude/skills` and linked for Codex:
`gh-stack` (github/gh-stack at its latest release) and `confluence` (from confluence-cli).

## Claude agents

- `implementer`: mid-tier worker, newest model at low effort.
- `python-reviewer`, `typescript-reviewer`: independent diff review against repo docs; findings gate
  the draft PR.
- `plan-reviewer`: reviews a plan or PR breakdown before the user sees it.
- `prompt-specialist`: writes and reviews agent instructions (CLAUDE.md, rules, skills, agents).

The reviewer roles began as [BonJarber/claude-config](https://github.com/BonJarber/claude-config)
(MIT) and were rewritten for current models: one-line descriptions, repo docs as the standard,
no emphasis markers.
