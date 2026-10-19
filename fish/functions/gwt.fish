function gwt --description 'Manage the current worktree or a new feature worktree'
    if test (count $argv) -eq 0
        echo 'Usage: gwt open [-p park/wtN] [-w feature-suffix] <component/topic>'
        echo '       gwt close [current-component/topic]'
        return 1
    end
    switch $argv[1]
        case open
            git-worktree-open $argv[2..-1]
        case close
            git-worktree-close $argv[2..-1]
        case '*'
            echo "Unknown gwt subcommand: $argv[1]" >&2
            return 1
    end
end
