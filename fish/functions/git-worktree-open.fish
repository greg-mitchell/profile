function git-worktree-open --description "Open a persistent agent worktree and switch to branch USER/BRANCH_NAME"
    # Parse arguments
    set -l branch_name ""
    set -l worktree_suffix "agent-wt1"

    # Parse options
    while test (count $argv) -gt 0
        switch $argv[1]
            case -w --worktree-suffix
                if test (count $argv) -lt 2
                    echo "Error: --worktree-suffix requires a value"
                    return 1
                end
                set worktree_suffix $argv[2]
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
        echo "  -w, --worktree-suffix SUFFIX  Worktree suffix (default: agent-wt1)"
        echo ""
        echo "Opens a persistent agent worktree and creates/switches to branch USER/<branch-name>."
        echo "The worktree is created once at ../REPO_SUFFIX and reused for all branches."
        echo ""
        echo "Examples:"
        echo "  git-worktree-open feature-a"
        echo "    Worktree: ../core_agent-wt1, Branch: greg.mitchell/feature-a"
        echo "  git-worktree-open -w agent-wt2 feature-b"
        echo "    Worktree: ../core_agent-wt2, Branch: greg.mitchell/feature-b"
        return 1
    end

    set BRANCH_NAME $branch_name

    # Special handling for "main" - switch to original repo
    if test "$BRANCH_NAME" = "main"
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

    # Calculate persistent worktree directory
    set REPO_DIR (basename "$REPO_ROOT")
    set WORKTREE_DIR (dirname "$REPO_ROOT")/"$REPO_DIR"_"$worktree_suffix"

    # One-time setup: Create worktree if it doesn't exist
    if not test -d "$WORKTREE_DIR"
        echo "Creating persistent agent worktree at $WORKTREE_DIR..."

        # Create worktree on main branch
        git -C "$REPO_ROOT" worktree add "$WORKTREE_DIR" main
        if test $status -ne 0
            echo "Error: Failed to create worktree"
            return 1
        end

        # Symlink .claude config if it exists
        if test -d "$REPO_ROOT/.claude"
            if test -L "$WORKTREE_DIR/.claude"
                # Already a symlink, leave it alone
                echo "✓ .claude symlink already exists"
            else if test -e "$WORKTREE_DIR/.claude"
                # Regular directory/file exists, warn and skip
                echo "⚠ Warning: $WORKTREE_DIR/.claude already exists (not a symlink), skipping"
            else
                # Doesn't exist, create symlink
                ln -s "$REPO_ROOT/.claude" "$WORKTREE_DIR/.claude"
                echo "✓ Symlinked .claude config"
            end
        end

        # Copy all CLAUDE.local.md files, preserving directory structure
        set -l claude_files (find "$REPO_ROOT" -name "CLAUDE.local.md" -type f)
        if test (count $claude_files) -gt 0
            for claude_file in $claude_files
                set -l relative_path (string replace "$REPO_ROOT/" "" "$claude_file")
                set -l target_dir (dirname "$WORKTREE_DIR/$relative_path")
                mkdir -p "$target_dir"
                cp "$claude_file" "$WORKTREE_DIR/$relative_path"
            end
            echo "✓ Copied CLAUDE.local.md files"
        end

        echo "✓ Persistent worktree created"
    end

    # Switch to worktree
    cd "$WORKTREE_DIR"

    # Update main branch (handle whether it's checked out or not)
    set CURRENT_BRANCH (__git_current_branch)
    if test "$CURRENT_BRANCH" = "main"
        # If on main, just pull
        git pull origin main
    else
        # If on another branch, fetch main directly
        git fetch origin main:main
    end

    # Check if branch already exists
    if git show-ref --verify --quiet "refs/heads/$USER_BRANCH"
        # Branch exists, checkout
        git checkout "$USER_BRANCH"
        echo "✓ Switched to existing branch $USER_BRANCH"
    else
        # Branch doesn't exist, create from main
        git checkout -b "$USER_BRANCH" main
        echo "✓ Created new branch $USER_BRANCH"
    end
end