# Completions for gwt function with subcommands

# Subcommand completions
complete -c gwt -f -n '__fish_use_subcommand' -a 'open' -d 'Create and switch to a git worktree'
complete -c gwt -f -n '__fish_use_subcommand' -a 'close' -d 'Close worktree and delete branch'
complete -c gwt -f -n '__fish_use_subcommand' -a 'set-prefix' -d 'Set default worktree prefix'

# Arguments for 'open' subcommand
complete -c gwt -f -n '__fish_seen_subcommand_from open' -a '(__git_worktree_open_completions)'

# Arguments for 'close' subcommand
complete -c gwt -f -n '__fish_seen_subcommand_from close' -a '(__git_worktree_close_completions)'

# Options
complete -c gwt -s p -l worktree-prefix -d 'Set worktree location prefix (open subcommand only)' -r