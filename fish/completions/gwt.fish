complete -c gwt -f -n '__fish_use_subcommand' -a open -d 'Open a branch here or in a new feature worktree'
complete -c gwt -f -n '__fish_use_subcommand' -a close -d 'Close only the current branch and park or remove its worktree'
complete -c gwt -f -n '__fish_seen_subcommand_from open' -a '(__git_worktree_open_completions)'
complete -c gwt -f -n '__fish_seen_subcommand_from close' -a '(__git_worktree_close_completions)'
complete -c gwt -n '__fish_seen_subcommand_from open' -s p -l parking-branch -d 'Validate current persistent parking slot' -r
complete -c gwt -n '__fish_seen_subcommand_from open' -s w -l worktree-suffix -d 'Create a new feature worktree' -r
complete -c gwt -n '__fish_seen_subcommand_from close' -s f -l force -d 'Compatibility option; persistent worktrees are never removed'
