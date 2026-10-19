#!/usr/bin/env bash
set -euo pipefail
if (( $# )); then
    echo 'Usage: git closebranch (closes the current branch only)' >&2
    exit 1
fi
root=$(git rev-parse --show-toplevel)
current=$(git symbolic-ref --quiet --short HEAD || true)
configured=$(git config --worktree --get worktree.parkingBranch || true)
parking=''
case "$(basename "$root")" in
    core) parking=park/wt0 ;;
    core_agent-wt[1-3]) parking="park/wt${root##*wt}" ;;
esac
if [[ -n "$parking" && -n "$configured" && "$configured" != "$parking" ]]; then
    echo "Wrong parking configuration for $root: $configured; expected $parking. Correct it with git config --worktree worktree.parkingBranch $parking" >&2
    exit 1
fi
if [[ -z "$parking" && -n "$configured" ]]; then
    echo "Unexpected parking configuration in a feature worktree: $configured" >&2
    exit 1
fi
if [[ "$current" == main || "$current" == default ]]; then
    echo 'Refusing to close the main/default branch. Switch to the correct parking branch explicitly.' >&2
    exit 1
fi
if [[ "$current" == park/* && "$current" != "$parking" ]]; then
    echo "Wrong parking branch checked out: $current; expected ${parking:-a feature branch}" >&2
    exit 1
fi
if ! git diff --quiet || ! git diff --cached --quiet; then
    echo 'Commit or stash tracked changes before closing; no files or branches were changed.' >&2
    exit 1
fi
if [[ -e "$(git rev-parse --git-path MERGE_HEAD)" || -d "$(git rev-parse --git-path rebase-merge)" ||
      -d "$(git rev-parse --git-path rebase-apply)" || -e "$(git rev-parse --git-path CHERRY_PICK_HEAD)" ||
      -e "$(git rev-parse --git-path REVERT_HEAD)" || -d "$(git rev-parse --git-path sequencer)" ]]; then
    echo 'Finish or abort the in-progress Git operation before closing.' >&2
    exit 1
fi
# An explicit destination avoids relying on origin's fetch refspec or a stale origin/main.
git fetch origin +refs/heads/main:refs/remotes/origin/main
if [[ -n "$parking" ]]; then
    # Bypass the stale parking tree; Git still protects dirty and untracked files and other worktrees.
    git switch --no-overwrite-ignore --no-track -C "$parking" refs/remotes/origin/main
    git config extensions.worktreeConfig true
    git config --worktree worktree.parkingBranch "$parking"
else
    git switch --no-overwrite-ignore --detach refs/remotes/origin/main
fi
if [[ -n "$current" && "$current" != "$parking" ]]; then
    # Squash merges do not mark the original feature commits as merged.
    git branch -D "$current"
fi
if [[ -z "$parking" ]]; then
    echo 'Detached at origin/main. Run gwt close to remove this feature worktree.'
fi
