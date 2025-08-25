function git-worktree-close --description "Close worktree and delete the feature branch"
    # Parse arguments
    set -l target_branch ""
    if test (count $argv) -eq 1
        set target_branch $argv[1]
    else if test (count $argv) -gt 1
        echo "Usage: git-worktree-close [branch-name]"
        echo ""
        echo "Close a worktree and delete its branch."
        echo "If no branch-name is provided, closes the current worktree."
        echo ""
        echo "Examples:"
        echo "  git-worktree-close           # Close current worktree"
        echo "  git-worktree-close feature-a # Close feature-a worktree"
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
    
    # Determine which worktree to close
    if test -n "$target_branch"
        # Close specified worktree
        set -l worktree_prefix (test -n "$GWT_DEFAULT_PREFIX"; and echo "$GWT_DEFAULT_PREFIX"; or echo "../{repo}-{branch}")
        set -l repo_dir (basename "$REPO_ROOT")
        set WORKTREE_ROOT (string replace -a '{repo}' "$repo_dir" "$worktree_prefix")
        set WORKTREE_ROOT (string replace -a '{branch}' "$target_branch" "$WORKTREE_ROOT")
        set CURRENT_BRANCH "$USER/$target_branch"
        
        # Verify worktree exists
        if not test -d "$WORKTREE_ROOT"
            echo "Error: Worktree for branch '$target_branch' not found at $WORKTREE_ROOT"
            return 1
        end
    else
        # Close current worktree (original behavior)
        set WORKTREE_ROOT "$REPO_ROOT"
        
        # Check if this is actually a worktree (not the main repo)
        if test "$WORKTREE_ROOT" = "$MAIN_REPO_PATH"
            echo "Error: Already in main repository, not a worktree"
            echo "Use: git-worktree-close <branch-name> to close a specific worktree"
            return 1
        end
        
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
    
    
    # Switch to main repository
    cd "$MAIN_REPO_PATH"
    if test $status -ne 0
        echo "Error: Could not switch to main repository"
        return 1
    end
    
    # Remove the worktree
    git worktree remove "$WORKTREE_ROOT" --force
    if test $status -ne 0
        echo "Error: Could not remove worktree"
        return 1
    end
    
    # Switch to main branch and pull latest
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
    
end