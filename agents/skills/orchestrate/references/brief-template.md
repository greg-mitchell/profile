# Worker brief template

Fill every section. A vague brief produces a wrong PR, a real billed sandbox, or a sub-subagent.

```
Task: <one sentence, imperative>
Package: <path>. Work only inside it. Run every command from this directory.
Worktree: <absolute path>. Branch: <branch>. Do not switch branches or touch other worktrees.

Goal and acceptance
- <behavior 1, observable>
- <behavior 2>
- Done when: <the package's verification recipe> passes in the package directory and the behaviors
  above are covered by tests sized like the neighboring test files.

Scope boundaries
- Do not change <files/modules> even if tempting.
- If you find a pre-existing bug or a nearby improvement, report it in your summary; do not fix it.
- Do not add PR-plan references to code or comments (no TODO(pr3), no "future PR will").
- Do not delegate to another agent. Do the work yourself.

Repo conventions
- Read AGENTS.md at the repo root and <package>/AGENTS.md if present, then the style and testing
  docs they list. Path-scoped rules are not preloaded for you.
- <the two or three repo rules this task is most likely to violate, stated in one line each>
- Tests assert one behavior each through the public interface; see the repo testing guide.
- If this unit fixes a bug: reproduce it with a failing test before changing code, and paste the
  failure output in your report.

Safety
- Do not run <name the repo's commands that create billed compute, deploy, or touch shared
  infrastructure>, including for ad hoc verification. Verify by reading tests, running unit tests,
  or a CLI runner with mocked clients. If you believe you must execute one, stop and report.

Patterns to follow
- <file:line of an existing example to copy>

Scratch files
- Use <state-dir>/scratch/<effort-slug>/<unit-slug>_<name> (resolve <state-dir>/scratch/<effort-slug>
  via orchestrate-state.sh scratch-dir <effort-slug>). Do not use a shared name like pr_body.md.

Report back
- Files changed, with one line each on why.
- Commands run and their results (paste failures verbatim).
- Assumptions made where the brief was ambiguous.
- Follow-ups noticed but not done.
Do not commit or push. The orchestrator handles git.
```

## Review-gate brief

```
Review the uncommitted diff in <worktree> against this brief: <paste brief>.
Read AGENTS.md and the docs it lists first. Report only findings the author would fix,
ordered by severity, with file:line. Do not edit files.
```

## Fix brief

```
Address these review findings in <worktree>: <paste findings verbatim>.
Same scope boundaries and safety rules as the original brief. Report what you changed per finding
and any finding you disagree with, with the reason.
```
