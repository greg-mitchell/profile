function __git_list_worktrees --description "List all worktrees with their branch names"
    # Get the main repo path for consistent pattern matching
    set -l main_repo_path (__git_main_repo_path)
    if test -z "$main_repo_path"
        return 1
    end
    
    # Get the current worktree prefix (saved config or default)
    set -l worktree_prefix (test -n "$GWT_DEFAULT_PREFIX"; and echo "$GWT_DEFAULT_PREFIX"; or echo "../{repo}-{branch}")
    
    # Find existing worktrees using git worktree list
    set -l worktrees (git worktree list --porcelain 2>/dev/null | grep '^worktree ')
    for worktree_line in $worktrees
        set -l worktree_path (string replace 'worktree ' '' "$worktree_line")
        # Skip the main repository worktree
        if test "$worktree_path" = "$main_repo_path"
            continue
        end
        
        # Extract branch name from worktree path
        set -l branch_name (__git_extract_branch_from_worktree_path "$worktree_path" "$worktree_prefix" "$main_repo_path")
        if test -n "$branch_name"
            echo "$branch_name"
        end
    end
end