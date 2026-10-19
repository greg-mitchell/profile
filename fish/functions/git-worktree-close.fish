function git-worktree-close --description 'Close only the current feature branch and park or remove its worktree'
    argparse 'f/force' -- $argv; or return 1
    if test (count $argv) -gt 1
        echo 'Usage: gwt close [current-component/topic]' >&2
        return 1
    end
    set -l root (git rev-parse --show-toplevel); or return 1
    set -l common (git rev-parse --path-format=absolute --git-common-dir); or return 1
    set -l current (git branch --show-current); or return 1
    if test (count $argv) -eq 1
        set -l target $argv[1]
        if not string match -q 'greg/*' -- $target
            set target greg/$target
        end
        if test "$target" != "$current"
            echo 'Only the current branch can be closed.' >&2
            return 1
        end
    end
    switch (basename "$root")
        case core core_agent-wt1 core_agent-wt2 core_agent-wt3
            if set -q _flag_force
                echo 'Persistent worktrees cannot be removed, even with --force.' >&2
                return 1
            end
            git closebranch
            return $status
    end
    if test "$root" = (dirname "$common")
        echo 'Cannot remove the primary repository worktree.' >&2
        return 1
    end
    set -l changes (git status --porcelain --untracked-files=all); or return 1
    if test -n "$changes"
        echo 'Commit or stash all changes, including untracked files, before removing this worktree.' >&2
        return 1
    end
    git closebranch; or return 1
    cd (dirname "$root"); or return 1
    git --git-dir="$common" worktree remove "$root"
end
