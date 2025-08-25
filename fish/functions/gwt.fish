function gwt --description "Git worktree management with open and close subcommands"
    if test (count $argv) -eq 0
        echo "Usage: gwt <subcommand> [options]"
        echo ""
        echo "Subcommands:"
        echo "  open <branch-name>      Create and switch to a git worktree"
        echo "  close [branch-name]     Close worktree and delete branch"
        echo "  set-prefix <prefix>     Set default worktree prefix"
        echo ""
        echo "Examples:"
        echo "  gwt open feature-foo    # Creates worktree with branch USER/feature-foo"
        echo "  gwt close               # Closes current worktree and deletes branch"
        echo "  gwt close feature-bar   # Closes feature-bar worktree from anywhere"
        echo "  gwt set-prefix .worktree/{branch} # Set custom default prefix"
        return 1
    end
    
    set -l subcommand $argv[1]
    set -l remaining_args $argv[2..-1]
    
    switch $subcommand
        case open
            git-worktree-open $remaining_args
        case close
            git-worktree-close $remaining_args
        case set-prefix
            if test (count $remaining_args) -ne 1
                echo "Error: set-prefix requires exactly one argument"
                echo "Usage: gwt set-prefix <prefix>"
                return 1
            end
            set -U GWT_DEFAULT_PREFIX $remaining_args[1]
            echo "Default worktree prefix set to: $remaining_args[1]"
        case '*'
            echo "Error: Unknown subcommand '$subcommand'"
            echo "Run 'gwt' for usage information"
            return 1
    end
end