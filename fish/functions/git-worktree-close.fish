function git-worktree-close --description "Delete feature branch and optionally remove agent worktree"
    # Parse arguments
    set -l target_branch ""
    set -l force_remove false

    while test (count $argv) -gt 0
        switch $argv[1]
            case -f --force
                set force_remove true
                set argv $argv[2..-1]
            case '-*'
                echo "Error: Unknown option $argv[1]"
                return 1
            case '*'
                if test -z "$target_branch"
                    set target_branch $argv[1]
                    set argv $argv[2..-1]
                else
                    echo "Error: Too many arguments"
                    return 1
                end
        end
    end

    # Show usage if needed
    if test (count $argv) -gt 1
        echo "Usage: git-worktree-close [OPTIONS] [branch-name]"
        echo ""
        echo "Options:"
        echo "  -f, --force    Delete the entire agent worktree (not just the branch)"
        echo ""
        echo "Delete a feature branch and switch back to main workspace."
        echo "If no branch-name is provided, closes the current branch."
        echo "The agent worktree persists by default unless --force is used."
        echo ""
        echo "Examples:"
        echo "  git-worktree-close              # Delete current branch, keep worktree"
        echo "  git-worktree-close feature-a    # Delete feature-a branch"
        echo "  git-worktree-close --force      # Delete current branch AND remove worktree"
        return 1
    end

    # Get repository info
    set REPO_ROOT (__git_repo)
    if test $status -ne 0
        return 1
    end

    set MAIN_REPO_PATH (__git_main_repo_path)
    if test -z "$MAIN_REPO_PATH"
        echo "Error: Could not find main repository"
        return 1
    end

    # Determine which branch to close
    if test -n "$target_branch"
        set CURRENT_BRANCH "$USER/$target_branch"
    else
        # Get current branch name
        set CURRENT_BRANCH (__git_current_branch)
        if test $status -ne 0; or test -z "$CURRENT_BRANCH"
            echo "Error: Could not determine current branch"
            return 1
        end
    end

    # Don't allow closing main branch
    if test "$CURRENT_BRANCH" = "main"
        echo "Error: Cannot close main branch"
        return 1
    end

    # Check if we're in an agent worktree
    set IN_AGENT_WORKTREE false
    set AGENT_WORKTREE_PATH ""
    if test "$REPO_ROOT" != "$MAIN_REPO_PATH"
        set IN_AGENT_WORKTREE true
        set AGENT_WORKTREE_PATH "$REPO_ROOT"
    end

    # If in agent worktree and not force-removing, switch to detached HEAD on main
    # (Can't checkout main in both worktrees simultaneously)
    if test $IN_AGENT_WORKTREE = true; and test $force_remove = false
        git checkout --detach main
        if test $status -ne 0
            echo "Error: Could not detach HEAD in worktree"
            return 1
        end
        echo "✓ Prepared agent worktree for cleanup"
    end

    # Switch to main repository
    cd "$MAIN_REPO_PATH"
    if test $status -ne 0
        echo "Error: Could not switch to main repository"
        return 1
    end

    # Ensure we're on main branch in main repo
    git checkout main
    if test $status -ne 0
        echo "Error: Could not checkout main branch"
        return 1
    end

    git pull origin main
    if test $status -ne 0
        echo "Warning: Could not pull latest changes from origin"
    end

    # Delete the branch
    git branch -D "$CURRENT_BRANCH"
    if test $status -ne 0
        echo "Error: Could not delete branch '$CURRENT_BRANCH'"
        return 1
    end

    echo "✓ Deleted branch $CURRENT_BRANCH"

    # If --force, remove the entire worktree
    if test $force_remove = true; and test -n "$AGENT_WORKTREE_PATH"
        git worktree remove "$AGENT_WORKTREE_PATH" --force
        if test $status -ne 0
            echo "Error: Could not remove worktree at $AGENT_WORKTREE_PATH"
            return 1
        end
        echo "✓ Removed agent worktree at $AGENT_WORKTREE_PATH"
    end

    echo "✓ Back in main workspace"
end