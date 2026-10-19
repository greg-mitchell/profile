function __git_worktree_close_completions
    git branch --show-current 2>/dev/null | string match 'greg/*' | string replace -r '^greg/' ''
end
