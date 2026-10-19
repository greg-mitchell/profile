function __git_worktree_open_completions
    git for-each-ref --format='%(refname:short)' refs/heads/greg/ 2>/dev/null | string replace -r '^greg/' ''
end
