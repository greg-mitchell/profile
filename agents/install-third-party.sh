#!/usr/bin/env bash
# Install third-party skills from their sources into ~/.claude/skills, and link them for Codex.
# These are not vendored in this repo; re-run to update.
set -euo pipefail
dest="$HOME/.claude/skills"
mkdir -p "$dest" "$HOME/.codex/skills"

# gh-stack: GitHub's own skill, from the gh-stack repo at its latest release tag.
tag=$(gh api repos/github/gh-stack/releases/latest --jq .tag_name)
rm -rf "$dest/gh-stack"; mkdir -p "$dest/gh-stack"
gh api "repos/github/gh-stack/git/trees/$tag?recursive=1" \
    --jq '.tree[] | select(.type=="blob" and (.path|startswith("skills/gh-stack/"))) | .path' |
while read -r path; do
    rel="${path#skills/gh-stack/}"
    mkdir -p "$dest/gh-stack/$(dirname "$rel")"
    gh api "repos/github/gh-stack/contents/$path?ref=$tag" -H "Accept: application/vnd.github.raw" > "$dest/gh-stack/$rel"
done
echo "gh-stack $tag -> $dest/gh-stack"

# confluence: shipped with confluence-cli (brew), which installs its own skill files.
if command -v confluence >/dev/null; then
    confluence install-skill --dest "$dest/confluence" -y >/dev/null
    echo "confluence -> $dest/confluence"
else
    echo "skip: confluence-cli not installed" >&2
fi

for s in gh-stack confluence; do
    [[ -d "$dest/$s" && ! -e "$HOME/.codex/skills/$s" ]] && ln -s "$dest/$s" "$HOME/.codex/skills/$s" && echo "linked $s for Codex"
done
true
