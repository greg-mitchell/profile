# Git and PR mechanics

Grounded in the Orion-Medicines/core checkout as of 2026-09-09. Re-verify with `--help` if a command
misbehaves; do not invent flags.

## Branches

Local branches are `work/<topic>`; the remote branch is `greg/<topic>`. A local pre-push hook
(`.git/hooks/pre-push`, shared by all worktrees) enforces this and sets tracking config on a correct
push. `park/*` and `zzref/*` never push. `hold/*` follows the `work/*` rule.

```bash
git switch -c work/<topic> origin/main          # or base on the parent unit's branch for a stack
git push -u origin HEAD:greg/<topic>            # first push; hook records tracking
git push                                        # later pushes
```

If the hook rejects with "must track", the branch was pushed wrongly before. Fix with
`git config branch.work/<topic>.merge refs/heads/greg/<topic>` and push again.

## Worktrees

Siblings of the main checkout, named for the unit:

```bash
git worktree add ~/projects/OrionMedicine/core_agent-<slug> -b work/<topic> origin/main
```

Why siblings and not `/tmp`: `/tmp` is cleared on reboot, so a paused effort resumes into a missing
directory and uncommitted work is gone. Siblings survive, and the user can open them in the IDE.
The cost is manual cleanup, so cleanup is a required step, not a sweep:

- Remove the worktree as soon as the draft PR is pushed: `git worktree remove <path>`. The user
  edits branches in the main checkout, and a branch pinned in a worktree blocks that checkout.
- Never under `.claude/worktrees` or anywhere inside a checkout; the IDE indexes the copies.
- Never share a worktree between two concurrent workers.
- Delete the local branch after merge with `git branch -D` (squash merges defeat `-d`).
- At effort end: `git worktree list`, `git worktree prune`, and cross-check branches against
  `gh pr list --state all --head greg/<topic>`.

## Draft PRs

```bash
gh pr create --draft --base main --head greg/<topic> --title "[<pkg>] <Imperative title>" \
  --body-file <scratchpad>/<slug>_pr_body.md
```

- Title tag is the package (`[api]`, `[xaira-cli]`). Imperative mood, under 80 characters.
- Body has a Testing section. Write the body file, check it exists, then run `gh`. Never chain the
  write and the `gh` call with `&&`.
- Never overwrite a PR body with `gh pr edit --body-file` without reading the current body first;
  the user edits bodies on GitHub.

## Stacked PRs

`gh stack init/add/push/submit` assume the local branch name is the remote name, which breaks the
`work/` to `greg/` mapping. Use the link form, which works on PR numbers and needs no local state:

```bash
gh stack link <bottom-pr> <next-pr> [<top-pr>...]   # bottom to top; also inserts below existing members
gh stack link <stack-number> <new-pr>               # append to the top only
```

- Each PR's base must be the previous PR's head branch. Set `--base greg/<parent-topic>` at
  creation.
- A stack whose lower branches were auto-deleted on merge cannot be extended. Start a new stack
  from the first live parent.
- Inspect a stack read-only via GraphQL (`pullRequest(number){ stack { ... } }`); `gh stack view`
  needs local tracking that `link` never creates.
- Stack numbers share the issue/PR sequence, so a missing PR number is often a stack.

## Revising a PR

Before any rebase or force-push:

```bash
gh pr view <n> --json isDraft,reviews,reviewDecision
```

Draft with no reviews: amend or rebase and `git push --force-with-lease` is fine. Out of draft or
any review activity: add commits and `git merge origin/main`; never force-push. This preserves
review comments.

## Version bumps

`just bump patch|minor|major` in the package directory, included in the feature commit. It triggers
deployment after merge. Never edit version fields by hand. Parallel PRs in one package may conflict
on the Justfile version; that is accepted.
