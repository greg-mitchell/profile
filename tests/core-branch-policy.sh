#!/usr/bin/env bash
set -u
if (( $# == 0 )); then
    profile_root=$(cd "$(dirname "$0")/.." && pwd)
    installed_impl=$(mktemp -d /private/tmp/branch-policy-impl.XXXXXX)
    ln -s "$profile_root/scripts/branch-policy-pre-push.sh" "$installed_impl/pre-push"
    ln -s "$profile_root/agents/orgs/orion-medicines/branch-policy.gitconfig" "$installed_impl/branch-policy.gitconfig"
    ln -s "$profile_root/scripts/git-pull-brd.sh" "$installed_impl/closebranch"
    for function_name in gwt git-worktree-open git-worktree-close; do
        ln -s "$profile_root/fish/functions/$function_name.fish" "$installed_impl/$function_name.fish"
    done
    set -- "$installed_impl" extended
fi
impl=${1:?implementation directory}
impl=$(cd "$impl" && pwd)
suite=$(mktemp -d /private/tmp/branch-policy-test.XXXXXX)
passed=0
failed=0
setup() {
    case_dir=$(mktemp -d "$suite/case.XXXXXX")
    git init -q --bare "$case_dir/origin"
    git init -q -b main "$case_dir/core"
    cd "$case_dir/core" || exit 1
    git config user.name Test
    git config user.email test@example.invalid
    git config orion.branch-author greg
    git config include.path "$impl/branch-policy.gitconfig"
    mkdir -p service/api package/xaira-cli
    echo old > file
    echo old > obsolete
    git add .
    git commit -qm initial
    git remote add origin "$case_dir/origin"
    git push -q origin main
    git config extensions.worktreeConfig true
    git config --worktree worktree.parkingBranch park/wt0
    git branch park/wt0
    git switch -qc greg/api/test
}
check() {
    local name=$1
    setup
    if "$name" > "$case_dir/output" 2>&1; then
        echo "PASS $name"
        passed=$((passed + 1))
    else
        echo "FAIL $name"
        cat "$case_dir/output"
        failed=$((failed + 1))
    fi
}
reject_push() {
    local source=$1 target=$2
    printf '%s %s %s %s\n' "$source" "$(git rev-parse HEAD)" "$target" 0000000000000000000000000000000000000000 | bash "$impl/pre-push" origin unused
    local result=$?
    if [[ $result == 0 ]]; then echo "Expected push rejection, got success"; return 1; fi
}
test_push_when_arbitrary_branch_raises_rejection() { reject_push refs/heads/random refs/heads/greg/api/test; }
test_push_when_main_branch_raises_rejection() { reject_push refs/heads/main refs/heads/main; }
test_push_when_missing_component_raises_rejection() { reject_push refs/heads/greg/test refs/heads/greg/test; }
test_push_when_different_remote_name_raises_rejection() { reject_push refs/heads/greg/api/test refs/heads/greg/api/other; }
test_close_when_dirty_raises_without_losing_edits() {
    echo edited > file
    bash "$impl/closebranch"
    local result=$?
    [[ $result != 0 && $(cat file) == edited ]] || { echo "Expected dirty close refusal with edits preserved"; return 1; }
}
test_close_when_obsolete_parking_file_returns_updated_parking_branch() {
    git rm -q obsolete
    git commit -qm remove
    git push -q origin HEAD:main
    echo precious > obsolete
    bash "$impl/closebranch" || return 1
    [[ $(git branch --show-current) == park/wt0 ]] || return 1
    [[ $(cat obsolete) == precious ]] || return 1
}
test_close_when_wrong_slot_raises_rejection() {
    git config --worktree worktree.parkingBranch park/wt1
    git branch park/wt1
    bash "$impl/closebranch"
    local result=$?
    [[ $result != 0 && $(git branch --show-current) == greg/api/test ]] || { echo "Expected wrong parking slot rejection before mutation"; return 1; }
}
accept_push() {
    printf '%s %s %s %s\n' "$1" "$(git rev-parse HEAD)" "$2" 0000000000000000000000000000000000000000 | bash "$impl/pre-push" "${3:-origin}" unused
}
fish_run() {
    git config alias.closebranch "!bash $impl/closebranch"
    IMPL="$impl" fish --no-config -c 'source "$IMPL/git-worktree-open.fish"; source "$IMPL/git-worktree-close.fish"; source "$IMPL/gwt.fish"; eval $argv[1]' "$1"
}
test_push_when_matching_names_returns_success() { accept_push refs/heads/greg/api/test refs/heads/greg/api/test; }
test_push_when_xaira_component_raises_rejection() { reject_push refs/heads/greg/xaira-cli/test refs/heads/greg/xaira-cli/test; }
test_push_when_legacy_branch_raises_rejection() { reject_push refs/heads/work/api/test refs/heads/greg/api/test; }
test_push_when_commit_source_raises_rejection() { reject_push "$(git rev-parse HEAD)" refs/heads/greg/api/test; }
test_push_when_deleting_main_raises_rejection() { reject_push '(delete)' refs/heads/main; }
test_push_when_deleting_feature_returns_success() { accept_push '(delete)' refs/heads/greg/api/test; }
test_push_when_HEAD_source_returns_success() { accept_push HEAD refs/heads/greg/api/test; }
test_push_when_tracking_main_raises_rejection() {
    git config branch.greg/api/test.remote origin
    git config branch.greg/api/test.merge refs/heads/main
    reject_push refs/heads/greg/api/test refs/heads/greg/api/test
}
test_push_when_other_remote_raises_rejection() { ! accept_push refs/heads/greg/api/test refs/heads/greg/api/test other; }
test_push_when_no_pattern_configured_returns_success() {
    git config --unset include.path
    accept_push refs/heads/random refs/heads/main other
}
test_push_when_configured_forbid_matches_raises_rejection() {
    git config --add branchPolicy.forbid '^greg/api/'
    reject_push refs/heads/greg/api/test refs/heads/greg/api/test
}
test_close_when_missing_parking_returns_parking_branch() {
    git branch -D park/wt0 >/dev/null
    bash "$impl/closebranch" || return 1
    [[ $(git branch --show-current) == park/wt0 ]]
}
test_close_when_parking_occupied_raises_without_deleting_feature() {
    git worktree add -q "$case_dir/other" park/wt0
    ! bash "$impl/closebranch" || return 1
    git show-ref --verify --quiet refs/heads/greg/api/test
}
test_close_when_fetch_fails_returns_original_branch() {
    git remote set-url origin "$case_dir/missing"
    ! bash "$impl/closebranch" || return 1
    [[ $(git branch --show-current) == greg/api/test ]]
}
test_close_when_untracked_collision_raises_without_losing_file() {
    git rm -q file
    git commit -qm remove
    echo precious > file
    ! bash "$impl/closebranch" || return 1
    [[ $(cat file) == precious ]]
}
test_close_when_subdirectory_returns_correct_parking() {
    mkdir -p service/api
    cd service/api || return 1
    bash "$impl/closebranch" || return 1
    [[ $(git branch --show-current) == park/wt0 ]]
}
test_open_when_no_suffix_returns_current_worktree() {
    fish_run 'gwt open cli/new; or exit 1; test (git rev-parse --show-toplevel) = "$PWD"'
}
test_open_when_no_suffix_returns_symmetric_upstream() {
    fish_run 'gwt open cli/new' || return 1
    [[ $(git config branch.greg/cli/new.merge) == refs/heads/greg/cli/new ]]
}
test_open_when_wrong_parking_raises_rejection() { ! fish_run 'gwt open -p park/wt1 cli/new'; }
test_open_when_persistent_suffix_raises_rejection() { ! fish_run 'gwt open -w agent-wt2 cli/new'; }
test_open_when_feature_suffix_returns_feature_worktree() {
    fish_run 'gwt open -w task cli/new' || return 1
    [[ $(git -C "$case_dir/core_task" branch --show-current) == greg/cli/new ]]
}
test_open_when_branch_occupied_returns_error() {
    git worktree add -qb greg/cli/new "$case_dir/other"
    ! fish_run 'gwt open cli/new' || return 1
    [[ $(git branch --show-current) == greg/api/test ]]
}
test_open_when_remote_branch_exists_returns_remote_commit() {
    git commit --allow-empty -qm remote
    git push -q origin HEAD:greg/cli/remote
    local expected=$(git rev-parse HEAD)
    git fetch -q origin
    fish_run 'gwt open cli/remote' || return 1
    [[ $(git rev-parse HEAD) == "$expected" ]]
}
test_gwt_close_when_persistent_returns_parking() {
    fish_run 'gwt close' || return 1
    [[ $(git branch --show-current) == park/wt0 ]]
}
test_gwt_close_when_force_persistent_raises_rejection() { ! fish_run 'gwt close --force'; }
test_gwt_close_when_different_target_raises_rejection() { ! fish_run 'gwt close api/other'; }
test_gwt_close_when_feature_worktree_returns_removed_directory() {
    git worktree add -qb greg/cli/new "$case_dir/core_task"
    cd "$case_dir/core_task" || return 1
    git config --worktree worktree.parkingBranch ''
    fish_run 'gwt close' || return 1
    [[ ! -e "$case_dir/core_task" ]]
}
test_gwt_close_when_feature_untracked_raises_without_deleting_branch() {
    git worktree add -qb greg/cli/new "$case_dir/core_task"
    cd "$case_dir/core_task" || return 1
    echo precious > untracked
    ! fish_run 'gwt close' || return 1
    git show-ref --verify --quiet refs/heads/greg/cli/new
}
test_open_when_feature_created_returns_no_inherited_parking() {
    fish_run 'gwt open -w task cli/new' || return 1
    [[ -z $(git -C "$case_dir/core_task" config --worktree --get worktree.parkingBranch) ]]
}
test_close_when_ignored_collision_raises_without_losing_file() {
    git rm -q file
    git commit -qm remove
    echo file >> "$(git rev-parse --git-path info/exclude)"
    echo precious > file
    ! bash "$impl/closebranch" || return 1
    [[ $(cat file) == precious ]]
}
test_close_when_linked_worktree_returns_its_parking_branch() {
    git worktree add -qb greg/cli/new "$case_dir/core_agent-wt3"
    cd "$case_dir/core_agent-wt3" || return 1
    git config --worktree worktree.parkingBranch park/wt3
    bash "$impl/closebranch" || return 1
    [[ $(git branch --show-current) == park/wt3 ]]
}
check test_push_when_arbitrary_branch_raises_rejection
check test_push_when_main_branch_raises_rejection
check test_push_when_missing_component_raises_rejection
check test_push_when_different_remote_name_raises_rejection
check test_close_when_dirty_raises_without_losing_edits
check test_close_when_obsolete_parking_file_returns_updated_parking_branch
check test_close_when_wrong_slot_raises_rejection
if [[ ${2:-} == extended ]]; then
    for test_name in $(declare -F | awk '{print $3}' | sort); do
        case "$test_name" in
            test_*)
                case "$test_name" in
                    test_push_when_arbitrary_branch*|test_push_when_main_branch*|test_push_when_missing_component*|test_push_when_different_remote_name*|test_close_when_dirty*|test_close_when_obsolete_parking_file*|test_close_when_wrong_slot*) continue ;;
                esac
                check "$test_name"
                ;;
        esac
    done
fi
printf '%s passed, %s failed; fixtures: %s\n' "$passed" "$failed" "$suite"
[[ $failed == 0 ]]
