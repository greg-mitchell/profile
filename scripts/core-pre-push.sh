#!/usr/bin/env bash
set -euo pipefail
remote_name=${1:?remote name required}
failure=0
error() {
    printf 'branch policy: %s\n' "$*" >&2
    failure=1
}
valid_branch() {
    [[ "$1" =~ ^greg/[a-z0-9][a-z0-9_-]*/.+$ && "$1" != greg/xaira-* ]] && git check-ref-format "refs/heads/$1" >/dev/null
}
while read -r local_ref local_oid remote_ref remote_oid; do
    case "$remote_ref" in
        refs/heads/*) remote_branch=${remote_ref#refs/heads/} ;;
        *) continue ;;
    esac
    if ! valid_branch "$remote_branch"; then
        error "remote branch must be greg/<component>/<topic>: $remote_branch"
        continue
    fi
    if [[ "$remote_name" != origin ]]; then
        error "branches must push to origin, not $remote_name"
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
        *) error "push a named greg/<component>/<topic> branch, not $local_ref"; continue ;;
    esac
    if ! valid_branch "$branch"; then
        error "local branch must be greg/<component>/<topic>: $branch"
        continue
    fi
    if [[ "$branch" != "$remote_branch" ]]; then
        error "local and remote branch names must match: use git push -u origin $branch"
    fi
    configured_remote=$(git config --get "branch.$branch.remote" || true)
    configured_merge=$(git config --get "branch.$branch.merge" || true)
    if [[ -n "$configured_remote" && "$configured_remote" != origin ]] ||
       [[ -n "$configured_merge" && "$configured_merge" != "refs/heads/$branch" ]]; then
        error "$branch has different upstream tracking; set branch.$branch.remote to origin and branch.$branch.merge to refs/heads/$branch"
    fi
done
exit "$failure"
