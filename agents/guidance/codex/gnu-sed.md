# GNU sed on this Mac

Login zsh/bash runs `/usr/libexec/path_helper`, which puts BSD `/usr/bin/sed` ahead of the Homebrew
GNU sed already on the inherited Fish PATH. Codex sets `allow_login_shell = false` for this reason.

When a Justfile recipe or script needs GNU sed and `command -v sed` does not resolve to
`/opt/homebrew/opt/gnu-sed/libexec/gnubin/sed`, prepend for the whole invocation so child scripts
inherit it:

```bash
PATH="/opt/homebrew/opt/gnu-sed/libexec/gnubin:$PATH" just <recipe>
```

For a one-off command, `/opt/homebrew/bin/gsed` also works. Do not rewrite project recipes or
reinstall sed for this local PATH ordering issue.
