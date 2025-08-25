function git-worktree-open --description "Create and switch to a git worktree with branch pattern USER/BRANCH_NAME"
    # Parse arguments - use saved config or default
    set -l worktree_prefix (test -n "$GWT_DEFAULT_PREFIX"; and echo "$GWT_DEFAULT_PREFIX"; or echo "../{repo}-{branch}")
    set -l branch_name ""
    
    # Parse options
    while test (count $argv) -gt 0
        switch $argv[1]
            case -p --worktree-prefix
                if test (count $argv) -lt 2
                    echo "Error: --worktree-prefix requires a value"
                    return 1
                end
                set worktree_prefix $argv[2]
                set argv $argv[3..-1]
            case '-*'
                echo "Error: Unknown option $argv[1]"
                return 1
            case '*'
                if test -z "$branch_name"
                    set branch_name $argv[1]
                    set argv $argv[2..-1]
                else
                    echo "Error: Too many arguments"
                    return 1
                end
        end
    end
    
    if test -z "$branch_name"
        echo "Usage: git-worktree-open [OPTIONS] <branch-name>"
        echo ""
        echo "Options:"
        echo "  -p, --worktree-prefix PREFIX  Set worktree location prefix (default: ../{repo}-{branch})"
        echo ""
        echo "Creates a git worktree with branch USER/<branch-name>"
        echo "If the worktree already exists, switches to it."
        echo "Copies all CLAUDE.local.md files from the repository to the worktree."
        echo ""
        echo "Variables in PREFIX:"
        echo "  {repo}   - Repository name (e.g., myrepo)"
        echo "  {branch} - Branch name (e.g., feature-a)"
        echo ""
        echo "Examples:"
        echo "  git-worktree-open feature-a"
        echo "    Creates: ../myrepo-feature-a with branch USER/feature-a"
        echo "  git-worktree-open -p .worktree/{branch} feature-a"
        echo "    Creates: .worktree/feature-a with branch USER/feature-a"
        echo "  git-worktree-open -p /tmp/{repo}-{branch} feature-a"
        echo "    Creates: /tmp/myrepo-feature-a with branch USER/feature-a"
        return 1
    end

    set BRANCH_NAME $branch_name
    
    # Special handling for "main" - switch to original repo
    if test "$BRANCH_NAME" = "main"
        # Find the main repository from git worktree list
        set MAIN_REPO_PATH (__git_main_repo_path)
        if test -z "$MAIN_REPO_PATH"
            echo "Error: Could not find main repository"
            return 1
        end
        cd "$MAIN_REPO_PATH"
        return 0
    end
    
    set USER_BRANCH "$USER/$BRANCH_NAME"

    set REPO_ROOT (__git_repo)
    if test $status -ne 0
        return 1
    end

    set ORIGINAL_BRANCH (__git_current_branch)

    # Calculate worktree directory using variable substitution
    set REPO_DIR (basename "$REPO_ROOT")
    set WORKTREE_DIR (string replace -a '{repo}' "$REPO_DIR" "$worktree_prefix")
    set WORKTREE_DIR (string replace -a '{branch}' "$BRANCH_NAME" "$WORKTREE_DIR")

    # If worktree directory already exists, just switch to it
    if test -d "$WORKTREE_DIR"
        cd "$WORKTREE_DIR"
        return 0
    end

    git checkout main
    git pull origin main

    # Check if branch already exists
    if git show-ref --verify --quiet "refs/heads/$USER_BRANCH"
        # Branch exists, create worktree from existing branch
        git worktree add "$WORKTREE_DIR" "$USER_BRANCH"
    else
        # Branch doesn't exist, create new branch and worktree
        git worktree add -b "$USER_BRANCH" "$WORKTREE_DIR" main
    end

    git checkout "$ORIGINAL_BRANCH"

    # Copy all CLAUDE.local.md files, preserving directory structure
    find "$REPO_ROOT" -name "CLAUDE.local.md" -type f | while read -l claude_file
        set -l relative_path (string replace "$REPO_ROOT/" "" "$claude_file")
        set -l target_dir (dirname "$WORKTREE_DIR/$relative_path")
        mkdir -p "$target_dir"
        cp "$claude_file" "$WORKTREE_DIR/$relative_path"
    end

    cd "$WORKTREE_DIR"
end