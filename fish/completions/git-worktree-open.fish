# Completions for git-worktree-open function
complete -c git-worktree-open -f -a '(__git_worktree_open_completions)'
complete -c git-worktree-open -s p -l worktree-prefix -d 'Set worktree location prefix' -r
