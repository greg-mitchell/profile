# Completions for git-worktree-open function

function __git_worktree_open_completions
    # Get current git repo root (works from worktrees too)
    set -l repo_root (grt)
    if test $status -ne 0; or test -z "$repo_root"
        return
    end
    
    # Always show "main" as first option to switch back to original repo
    echo -e "main\toriginal repo"
    
    # Parse command line to see if worktree-prefix is specified
    set -l worktree_prefix (test -n "$GWT_DEFAULT_PREFIX"; and echo "$GWT_DEFAULT_PREFIX"; or echo "../{repo}-{branch}")
    set -l args (commandline -opc)[2..-1]  # Skip the command name
    
    set -l i 1
    while test $i -le (count $args)
        if string match -q -- "-p" $args[$i]; or string match -q -- "--worktree-prefix" $args[$i]
            if test (math $i + 1) -le (count $args)
                set worktree_prefix $args[(math $i + 1)]
                break
            end
        end
        set i (math $i + 1)
    end
    
    # Find existing worktrees using git worktree list
    set -l worktrees (git worktree list --porcelain 2>/dev/null | grep '^worktree ')
    for worktree_line in $worktrees
        set -l worktree_path (string replace 'worktree ' '' "$worktree_line")
        # Skip the main repository worktree
        if test "$worktree_path" = "$repo_root"
            continue
        end
        
        # Extract branch name from worktree path
        set -l branch_name (__git_extract_branch_from_worktree_path "$worktree_path" "$worktree_prefix" "$repo_root")
        if test -n "$branch_name"
            echo -e "$branch_name\tworktree"
        end
    end
    
    # Find existing local branches (lower preference)
    set -l branches (git for-each-ref --format='%(refname:short)' refs/heads/ 2>/dev/null)
    for branch in $branches
        # Skip main/master branches
        if string match -q 'main' "$branch"; or string match -q 'master' "$branch"
            continue
        end
        
        # Extract feature name by removing any user-like prefix (everything before first slash)
        if string match -q '*/*' "$branch"
            set -l feature_name (string replace -r '^[^/]+/' '' "$branch")
            echo -e "$feature_name\tbranch"
        else
            # Branch without slash prefix
            echo -e "$branch\tbranch"
        end
    end
end

