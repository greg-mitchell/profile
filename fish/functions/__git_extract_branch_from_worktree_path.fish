function __git_extract_branch_from_worktree_path --description "Extract branch name from worktree path using prefix pattern"
    set -l worktree_path $argv[1]
    set -l worktree_prefix $argv[2]
    set -l repo_root $argv[3]
    
    # Extract branch name by reversing the prefix pattern logic
    set -l repo_dir (basename "$repo_root")
    set -l pattern_template (string replace -a '{repo}' "$repo_dir" "$worktree_prefix")
    
    # Split pattern at {branch} placeholder
    set -l pattern_parts (string split '{branch}' "$pattern_template")
    
    if test (count $pattern_parts) -ne 2
        # Pattern doesn't contain {branch}, can't extract
        return 1
    end
    
    set -l pattern_before $pattern_parts[1]
    set -l pattern_after $pattern_parts[2]
    
    # Convert relative path pattern to absolute for matching
    if string match -q '../*' "$pattern_before"
        # Pattern is relative to parent dir, make it relative to repo parent
        set -l repo_parent (dirname "$repo_root")
        set pattern_before (string replace '../' "$repo_parent/" "$pattern_before")
    end
    
    # Check if worktree path matches the pattern
    if string match -q "$pattern_before*$pattern_after" "$worktree_path"
        set -l branch_name (string replace "$pattern_before" '' "$worktree_path")
        set branch_name (string replace "$pattern_after" '' "$branch_name")
        echo "$branch_name"
    end
end