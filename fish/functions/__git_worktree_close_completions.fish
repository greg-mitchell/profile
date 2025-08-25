# Completions for git-worktree-close function

function __git_worktree_close_completions
    # List available worktrees for closing
    for branch in (__git_list_worktrees)
        echo -e "$branch\tworktree"
    end
end