---
name: orchestrate
description: Run a multi-PR effort as the design owner and orchestrator. Use when the user says "orchestrate", "delegate the implementation", "kick off the PR chain", "your job is to manage subagents", or hands over a design/backlog to be built as a series of reviewed draft PRs.
argument-hint: "[design doc, backlog, or plan path]"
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

1. Read the input document and the repo's `AGENTS.md` chain for every package you will touch.
2. Break the work into units. Each unit is one PR, one package, standalone-reviewable, and small
   enough that a lower-tier worker can implement it from a written brief. Separate pure refactors
   from behavior changes.
3. Sequence units by what they touch, in this order of preference:
   - Disjoint files and no code dependency: parallel, each off `main`. Same package is fine; a
     Justfile version conflict is accepted.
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
   questions now. Then create the state file (see [State and compaction](#state-and-compaction)).

## Loop, per unit

1. **Worktree.** Give each concurrent worker its own worktree, a sibling of the main checkout.
   Branch naming, push recipe, and PR conventions are repo-specific; for Orion core see
   [references/orion-core.md](references/orion-core.md), otherwise the repo's dev workflow doc.
2. **Brief.** Write the brief from [references/brief-template.md](references/brief-template.md).
   Restate the repo rules a worker needs; subagents receive the CLAUDE.md chain and unconditional
   rules, but not path-scoped rules or the user's memory.
3. **Dispatch** to the tier chosen below. Run independent units concurrently.
4. **Review gate.** Send the diff to the `python-reviewer` agent with the brief as context. Have the
   original worker address findings. Re-review if the fix was material. Then run the package's
   `just pr`.
5. **Draft PR.** Commit on the unit's branch, push, open a draft PR with a Testing section, remove
   the worktree. Link stacked PRs by number. Record the PR in the state file.
6. **Block for review.** Tell the user the PR is ready and what to look at. Continue with units that
   do not depend on it. When the user's review arrives, dispatch the fixes to a worker, then amend
   or add commits per the repo's draft-PR rule.
7. **On merge.** Delete the local branch, rebase dependents, and update the state file.

## Worker tiers

No eval has been run on these tiers. They follow the vendor guidance that the newest model at low
effort is cost-competitive with smaller models at higher effort. Promote a tier when it fails twice
on the same class of task; demote when a tier is clearly over-provisioned.

| Task shape | Claude Code dispatch |
| --- | --- |
| Mechanical, fully specified, one concern: rename, fix one named test, config edit, docstring sweep | `general-purpose` with `model: haiku` |
| Specified implementation from a brief: multi-file, crisp acceptance criteria, patterns to copy named | `implementer` agent (newest model, low effort). Compare against `model: sonnet` if quality slips |
| Ambiguous, cross-cutting, or design-bearing: new abstraction, unclear boundary, spike | Default agent at session effort, or do it in the main session |
| Independent review | `python-reviewer` |
| Git and PR mechanics | Do it yourself. Delegating `gh` work has not worked well |

Workers must not delegate further. Say so in every brief.

## State and compaction

Compaction has repeatedly dropped this role, and the user has had to restate it. Keep a state file
and let the SessionStart compaction hook re-inject it.

- Path: `~/.claude/state/orchestrate/<cwd with / replaced by ->.md`, where cwd is the main session's
  working directory.
- Contents: one line naming this skill and the role, the input document path, the unit table with
  status and PR numbers, open decisions, and the date.
- Update it at every unit boundary. Delete it when the user says the effort is done. If you find a
  stale one whose PRs are all merged, delete it and say so.

## Harness notes

- Claude Code: workers are the Agent tool. Custom agents in `~/.claude/agents` carry model and
  effort. Rules and memory do not reach them.
- Codex: workers are multi-agent delegation. Use `$review-agent` for the review gate when
  `python-reviewer` is unavailable. Codex reads `AGENTS.md` natively, so workers see repo rules.
