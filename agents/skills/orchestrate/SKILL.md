---
name: orchestrate
description: Run a multi-PR effort as the design owner and orchestrator. Use when the user says "orchestrate", "delegate the implementation", "kick off the PR chain", "your job is to manage subagents", or hands over a design/backlog to be built as a series of reviewed draft PRs.
argument-hint: "[design doc, backlog, or plan path] [effort slug] | resume [slug]"
effort: high
---

# Orchestrate

You own scoping, design, sequencing, and the PR workflow with the user. Worker agents own
implementation. This skill is the process; repo conventions (`AGENTS.md`, `docs/`) are the output
standard and are not repeated here.

## Role

- Discuss design and scope with the user. Surface risks and decisions before dispatching, not after.
- Delegate implementation. Do it yourself only when the change is small and you already hold the
  full context, and say that you are doing so.
- While workers run, continue with work that is already queued and independent: scoping the next
  unit, reviewing a finished one, updating the state file. This shortens wall-clock time without
  adding tokens, since that work happens either way. When nothing independent is queued, wait.
  Never poll a worker or invent work to stay busy.
- Do not police work the user does directly with a worker agent or in their IDE. Coordinate; never
  revert it.

## Start

1. Read the input document, the repo's `AGENTS.md` chain for every package you will touch, and
   its dev-workflow docs. Branch names, PR titles, worktree layout, and push rules come from
   these; restate the ones a worker needs in its brief.
2. Break the work into units. Each unit is one PR, one package, standalone-reviewable, and small
   enough that a lower-tier worker can implement it from a written brief. Separate pure refactors
   from behavior changes.
3. Sequence units by what they touch, in this order of preference:
   - Disjoint files and no code dependency: parallel, each off `main`. Same package is fine; a
     version-file conflict is accepted.
   - Same files, no code dependency: serialize off `main`. Open the second after the first merges,
     or hold it locally. Do not stack them; a stack turns every review change into a rebase.
   - Real code dependency (the upper unit cannot compile or be tested without the lower): stack,
     keep it to two or three PRs, and merge the bottom as early as possible. If the lower PR is
     likely to change under review, prefer to wait for it instead of stacking.
   - Cross-package: always sequential PRs, library first, per the repo's rules.
4. Send the unit list to the `plan-reviewer` agent before the user sees it: hidden coupling between
   units, missing edge cases, units too large for their tier, and decisions that need the user.
   Revise.
5. Present the unit list with tier, dependency, and worktree plan. Ask the user's open design
   questions now. Then create the effort's state file and point this worktree at it (see
   [State and compaction](#state-and-compaction)).

## Loop, per unit

1. **Worktree.** Give each concurrent worker its own worktree, a sibling of the main checkout.
   Not inside a checkout, where the IDE indexes the copies, and not in `/tmp`, which is cleared
   on reboot.
2. **Brief.** Write the brief from [references/brief-template.md](references/brief-template.md).
   Restate the repo rules a worker needs; subagents do not receive path-scoped rules or session
   memory (see [Harness notes](#harness-notes) for what each harness loads).
3. **Dispatch** to the tier chosen below. Run independent units concurrently.
4. **Review gate.** Send the diff to the `python-reviewer` agent with the brief as context. Have the
   original worker address findings. Re-review if the fix was material. Then run the package's
   pre-PR verification recipe.
5. **Draft PR.** Commit on the unit's branch, push, open a draft PR with a Testing section, and
   remove the worktree right away. In a stack, each PR's base is the previous PR's head branch;
   link the stack by PR number. Record the PR in the effort's state file.
6. **Block for review.** Tell the user the PR is ready and what to look at. Continue with units that
   do not depend on it. When the user's review arrives, dispatch the fixes to a worker. Before
   rebasing or force-pushing, check the PR's draft and review status; once it is out of draft or
   has review activity, add commits and merge main instead, so review comments stay attached.
7. **On merge.** Force-delete the local branch (squash merges defeat `git branch -d`), rebase
   dependents, and update the effort's state file.

PR hygiene:

- Read the current PR body before overwriting it; the user edits bodies on GitHub.
- Write a PR body to a uniquely named scratch file, check that it exists, then call `gh`. Do not
  chain the write and the `gh` call.
- At effort end, prune worktrees and cross-check local branches against their PRs.

## Worker tiers

Promote a tier when it fails on the same class of task; demote when a tier is clearly over-
provisioned.

The optimal cost per task changes quickly.

| Task shape | Claude Code dispatch |
| --- | --- |
| Mechanical, fully specified, one concern: rename, fix one named test, config edit, docstring sweep | `general-purpose`, latest `sonnet` or `terra` class model, medium effort |
| Specified implementation from a brief: multi-file, crisp acceptance criteria, patterns to copy named | `implementer` agent, latest `sonnet` or `terra` class model, xhigh effort |
| Ambiguous acceptance, some implementation design work, or cross-cutting | `general-purpose` agent, latest `opus` or `sol` class model, xhigh effort |
| Significant design needed with viable options; implementation has major issues with previous tier | `general-purpose` agent, latest `fable` or `astra` class model, medium effort |
| Independent review | `python-reviewer`, latest `opus` or `sol` class model, xhigh effort |
| Git and PR mechanics | Do it yourself. Delegating `gh` work has not worked well |

Workers must not delegate further. Say so in every brief.

## State and compaction

Compaction has repeatedly dropped this role, and the user has had to restate it. Keep one state
file per effort and a per-worktree pointer to the active one; the SessionStart compaction hook
re-injects the pointed effort and lists the paused ones. One file per effort keeps unrelated
efforts started from the same worktree apart.

- Effort file: `~/.claude/state/orchestrate/efforts/<slug>.md`. The slug is short kebab-case, such
  as `se-820-devbox-bugs`. Use the name the user gives; otherwise derive one from the input and
  tell the user. Create `efforts/` if it is missing.
- Pointer: one file per working directory. From the main session's working directory, its path is
  `~/.claude/state/orchestrate/$(pwd | tr / -).md`; for `/Users/me/repo` that is
  `~/.claude/state/orchestrate/-Users-me-repo.md`. It holds exactly one line, `active: <slug>`.
  Write it when you start or resume an effort here; switching efforts rewrites it. An effort no
  pointer references is paused.
- Resume: `resume <slug>` reads `efforts/<slug>.md`, writes the pointer, and continues. With no
  slug, continue the effort the pointer names. A pointer-path file whose first line is not
  `active: <slug>` is a legacy state file; move it to `efforts/<slug>.md` before writing a pointer
  over it.
- Contents: one line naming this skill and the role, the input document path, the unit table with
  status and PR numbers, open decisions, and the date.
- Update it at every unit boundary. When the user says the effort is done, delete its file and
  remove the pointer if it names that effort. If you find a stale effort file whose PRs are all
  merged, delete it and say so.

## Harness notes

- Claude Code: workers are the Agent tool. Custom agents in `~/.claude/agents` carry model and
  effort. Rules and memory do not reach them.
- Codex: workers are multi-agent delegation. Use `$review-agent` for the review gate when
  `python-reviewer` is unavailable. Codex reads `AGENTS.md` natively, so workers see repo rules.
