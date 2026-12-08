#!/usr/bin/env bash
# Install third-party skills from their sources via `gh skill install`.
# These skills are not vendored here; re-running ./install-third-party.sh installs
# or force-refreshes them across Claude Code, Codex, and Antigravity, and
# `gh skill update --all` updates tracked installations in place.
set -euo pipefail

if ! command -v gh >/dev/null; then
    echo "error: gh is required to install third-party skills" >&2
    exit 1
fi

# Clean up legacy artifacts before installing:
# - If ~/.codex/skills/{gh-stack,confluence} is a symlink, remove it.
# - If ~/.gemini/antigravity-cli/skills/{gh-stack,confluence} exists, remove it.
for s in gh-stack confluence; do
    p="$HOME/.codex/skills/$s"
    [[ -L "$p" ]] && rm "$p"
    rm -rf "$HOME/.gemini/antigravity-cli/skills/$s"
done

for agent in claude-code codex antigravity2.0; do
    gh skill install github/gh-stack skills/gh-stack --agent "$agent" --scope user --force
    gh skill install pchuri/confluence-cli --all --agent "$agent" --scope user --force
done
