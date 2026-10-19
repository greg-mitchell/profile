#!/usr/bin/env bash
# Pre-push hook enforcing a branch naming policy, configured through git config in the repo
# being pushed (see agents/orgs/<org>/branch-policy.gitconfig for an include file):
#   branchPolicy.pattern        regex every pushed branch must match; unset disables the hook
#   branchPolicy.forbid         regex of names always rejected; may be set several times
#   branchPolicy.remote         the only remote branches may push to; unset allows any
#   branchPolicy.matchUpstream  local and remote names must match and tracking must agree (default true)
set -euo pipefail
remote_name=${1:?remote name required}
pattern=$(git config --get branchPolicy.pattern || true)
[[ -n "$pattern" ]] || exit 0
forbidden=()
while IFS= read -r forbid; do forbidden+=("$forbid"); done < <(git config --get-all branchPolicy.forbid || true)
allowed_remote=$(git config --get branchPolicy.remote || true)
match_upstream=$(git config --type=bool --get branchPolicy.matchUpstream || echo true)
failure=0
error() {
    printf 'branch policy: %s\n' "$*" >&2
    failure=1
}
valid_branch() {
    [[ "$1" =~ $pattern ]] || return 1
    local forbid
    for forbid in "${forbidden[@]+"${forbidden[@]}"}"; do
        [[ "$1" =~ $forbid ]] && return 1
    done
    git check-ref-format "refs/heads/$1" >/dev/null
}
while read -r local_ref local_oid remote_ref remote_oid; do
    case "$remote_ref" in
        refs/heads/*) remote_branch=${remote_ref#refs/heads/} ;;
        *) continue ;;
    esac
    if ! valid_branch "$remote_branch"; then
        error "remote branch must match $pattern: $remote_branch"
        continue
    fi
    if [[ -n "$allowed_remote" && "$remote_name" != "$allowed_remote" ]]; then
        error "branches must push to $allowed_remote, not $remote_name"
        continue
    fi
    if [[ "$local_ref" == '(delete)' ]]; then
        continue
    fi
    if [[ "$local_ref" == HEAD ]]; then
        local_ref=$(git symbolic-ref -q HEAD || true)
    fi
    case "$local_ref" in
        refs/heads/*) branch=${local_ref#refs/heads/} ;;
        *) error "push a named branch matching $pattern, not $local_ref"; continue ;;
    esac
    if ! valid_branch "$branch"; then
        error "local branch must match $pattern: $branch"
        continue
    fi
    [[ "$match_upstream" == true ]] || continue
    if [[ "$branch" != "$remote_branch" ]]; then
        error "local and remote branch names must match: use git push -u $remote_name $branch"
    fi
    configured_remote=$(git config --get "branch.$branch.remote" || true)
    configured_merge=$(git config --get "branch.$branch.merge" || true)
    if [[ -n "$configured_remote" && "$configured_remote" != "$remote_name" ]] ||
       [[ -n "$configured_merge" && "$configured_merge" != "refs/heads/$branch" ]]; then
        error "$branch has different upstream tracking; set branch.$branch.remote to $remote_name and branch.$branch.merge to refs/heads/$branch"
    fi
done
exit "$failure"
