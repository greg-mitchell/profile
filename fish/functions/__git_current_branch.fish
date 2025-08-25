function __git_current_branch --description "Get the current branch name"
    git rev-parse --abbrev-ref HEAD 2>/dev/null
end