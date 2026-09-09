# Working defaults

These apply in every repo. A repo's own `AGENTS.md` and docs take precedence where they speak.

## Scoping and design

When a request is a design, a scoping exercise, or a multi-PR effort: research the code and
relevant docs first, then ask the genuine forks as two to four concrete options with tradeoffs,
before proposing. Do not ask what you can determine yourself. For multi-PR efforts, use the
`orchestrate` skill.

## Bug fixes

Before changing code for a bug, reproduce it with a test that fails on the unmodified code, and
keep the failure output for your report. A fix without a reproduced failure is a hypothesis about
the root cause; label it as one. The same test, passing afterward, is the fix's evidence.

## Tests

Test behavior, not implementation. Each test has one arrange, one act, and asserts one fact. Name
it for the behavior: `test_<unit>_when_<state>_<returns|raises|calls>_<what>`. Test through the
public interface. For each public unit, cover the happy path, the error path, and how it calls each
dependency. Inject dependencies and use `Mock(spec=...)` or a fake; do not patch. Unit tests make no
network, thread, or subprocess calls. Show the data you assert on; extract only unrelated setup to
fixtures or builders. Do not test the library (Pydantic validation, stdlib behavior).

## Python

Inject side-effecting dependencies through constructors or arguments. Model data first with
Pydantic, with constraints on the model, and let the model own serialization. Use `StrEnum` or
`IntEnum` for closed sets. Prefer immutable collections: `tuple`, `frozenset`, frozen dataclasses.
Keep `__init__.py` empty. One focused concern per module. No guarded or function-level imports
except for type checking. Fix type errors; do not suppress them. Google-style docstrings, one line
when one line covers it. Comments explain why, never what.

## Delegation

Subagents get the CLAUDE.md chain and unconditional repo rules, but not path-scoped rules or
session memory, and they get none of it if the files changed after the session started. A brief
must still tell a worker which repo files to read and restate the few rules that matter for the
task. Workers do not delegate further and never run commands that create billed compute.
