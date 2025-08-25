function __git_main_repo_path --description "Get the main repository path from git worktree list"
    git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p'
end