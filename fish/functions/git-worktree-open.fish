function git-worktree-open --description 'Open greg/COMPONENT/TOPIC in this worktree or a new feature worktree'
    set -l suffix ''
    set -l topic ''
    argparse 'w/worktree-suffix=' 'p/parking-branch=' -- $argv; or return 1
    if test (count $argv) -ne 1
        echo 'Usage: gwt open [-p park/wtN] [-w feature-suffix] <component/topic>' >&2
        return 1
    end
    set topic $argv[1]
    set -l branch $topic
    if not string match -q 'greg/*' -- $branch
        set branch greg/$topic
    end
    if not string match -rq '^greg/[a-z0-9][a-z0-9_-]*/.+$' -- $branch; or string match -rq '^greg/xaira-' -- $branch
        echo 'Use greg/<component>/<topic>; drop the xaira- prefix from the component.' >&2
        return 1
    end
    git check-ref-format --branch "$branch" >/dev/null; or return 1
    set -l root (git rev-parse --show-toplevel); or return 1
    set -l common (git rev-parse --path-format=absolute --git-common-dir); or return 1
    set -l main_root (dirname "$common")
    set -l expected_parking ''
    switch (basename "$root")
        case core
            set expected_parking park/wt0
        case core_agent-wt1 core_agent-wt2 core_agent-wt3
            set expected_parking park/(string replace 'core_agent-' '' -- (basename "$root"))
    end
    set -l configured (git config --worktree --get worktree.parkingBranch)
    if test -n "$configured"; and test "$configured" != "$expected_parking"
        echo "Wrong parking configuration: $configured; expected $expected_parking" >&2
        return 1
    end
    if set -q _flag_parking_branch
        if test -z "$expected_parking"; or test "$_flag_parking_branch" != "$expected_parking"
            echo "Parking branch must match this worktree: $expected_parking" >&2
            return 1
        end
    end
    if set -q _flag_worktree_suffix
        set suffix $_flag_worktree_suffix
        if set -q _flag_parking_branch; or not string match -rq '^[a-zA-Z0-9][a-zA-Z0-9_-]*$' -- "$suffix"
            echo 'Use -w with a feature suffix, without -p.' >&2
            return 1
        end
        set -l destination (dirname "$main_root")/(basename "$main_root")_$suffix
        if string match -rq '^(agent-)?wt[0-9]+$' -- "$suffix"; or test -e "$destination"
            echo 'The destination must be a new feature worktree, not a persistent slot or existing directory.' >&2
            return 1
        end
        git fetch origin '+refs/heads/main:refs/remotes/origin/main' '+refs/heads/greg/*:refs/remotes/origin/greg/*'; or return 1
        git config extensions.worktreeConfig true; or return 1
        if git show-ref --verify --quiet refs/heads/$branch
            git worktree add "$destination" "$branch"; or return 1
        else if git show-ref --verify --quiet refs/remotes/origin/$branch
            git worktree add --track -b "$branch" "$destination" refs/remotes/origin/$branch; or return 1
        else
            git worktree add --no-track -b "$branch" "$destination" refs/remotes/origin/main; or return 1
        end
        # Git can copy the source worktree's config into a new worktree.
        git -C "$destination" config --worktree worktree.parkingBranch ''; or return 1
        cd "$destination"; or return 1
    else
        git fetch origin '+refs/heads/main:refs/remotes/origin/main' '+refs/heads/greg/*:refs/remotes/origin/greg/*'; or return 1
        if git show-ref --verify --quiet refs/heads/$branch
            git switch "$branch"; or return 1
        else if git show-ref --verify --quiet refs/remotes/origin/$branch
            git switch --track -c "$branch" refs/remotes/origin/$branch; or return 1
        else
            git switch --no-track -c "$branch" refs/remotes/origin/main; or return 1
        end
        if test -n "$expected_parking"
            git config extensions.worktreeConfig true; or return 1
            git config --worktree worktree.parkingBranch "$expected_parking"; or return 1
        end
    end
    git config branch.$branch.remote origin; or return 1
    git config branch.$branch.merge refs/heads/$branch; or return 1
end
