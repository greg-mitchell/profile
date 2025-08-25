function __git_repo --description "Validate we're in a git repository"
    set -l repo_root (grt)
    if test $status -ne 0; or test -z "$repo_root"
        echo "Error: Not in a git repository"
        return 1
    end
    echo $repo_root
end