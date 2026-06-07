---
name: issue
description: Create GitHub issues using the ljs issue templates, following the project's label conventions. Use when asked to file an issue, create a bug report, or open a feature request.
---

# Create Issues

## How to create an issue

Use `gh issue create` — it will prompt you to select a template:

```sh
gh issue create
```

Three templates are available:
- **Bug Report** — description, reproduction, expected/actual behavior, root cause, fix sketch, test cases
- **Feature Request** — description, example, expected behavior, scope, impl notes, tests
- **Task** — description, deliverables, notes

Always check for duplicates first:

```sh
gh issue list --search "keyword"
```

## Label guide

Every issue must have at least one **area label** and one **type label**.

### bug vs enhancement

**This distinction matters.** A test262 test failing does NOT automatically mean bug.

- **`bug`** — Something implemented that produces wrong output. The code claims to handle this (parses the syntax, has the handler, etc.) but gives incorrect results, crashes, or deviates from spec on a case it attempted to cover.
- **`enhancement`** — Missing implementation. The parser rejects valid JS syntax it was never taught, a runtime method doesn't exist yet, or a whole feature category is unimplemented. This is not a bug — we just haven't built it yet.

| Label | When |
|-------|------|
| `bug` | Implemented feature produces wrong output, crashes, or behaves incorrectly |
| `enhancement` | Not yet implemented — missing syntax, missing method, missing feature |
| `documentation` | Docs changes only |
| `architecture` | Architectural design discussion, not an immediate implementation task |
| `question` | Needs discussion before categorization |

Also available: `duplicate`, `good first issue`, `help wanted`, `invalid`, `wontfix` — use sparingly.

### Area labels

Pick the component the issue touches. If it spans multiple areas, pick the one where the work starts.

| Label | Component |
|-------|-----------|
| `area:parser` | Parser — JS source → AST. Tokenizer, grammar rules, syntax support. |
| `area:codegen` | Codegen — pure Lua source builder. Builder functions, formatting. |
| `area:transpile` | Transpiler — AST → Lua translation, runtime helpers, semantic decisions. |
| `area:scoping` | Variable scoping, hoisting, TDZ, block/function/global scope. |
| `area:stdlib` | Standard library — Array, String, Number, Object, Promise, etc. |
| `area:prototype` | Prototype chain, `__index`/`__newindex`, property access semantics. |
| `area:console` | Console display and formatting. |

### Special labels

| Label | When |
|-------|------|
| `test262` | **Always add this** when the issue is derived from or references a test262 conformance gap. Use alongside an area label and type label. |

### Examples

```
# Parser rejects valid syntax it was never taught → enhancement, not bug
labels: enhancement, area:parser, test262

# Parser accepts syntax but produces wrong AST → bug
labels: bug, area:parser, test262

# Runtime method missing entirely → enhancement
labels: enhancement, area:stdlib, test262

# Runtime method exists but returns wrong value → bug
labels: bug, area:stdlib, test262

# Architecture discussion about scoping:
labels: architecture, area:scoping
```

## Issue title conventions

- Bug: `bug: <concise description>` (e.g. `bug: switch case lexical scoping — let/const not block-scoped`)
- Feature: `feat: <concise description>` (e.g. `feat: logical assignment operators (&&=, ||=, ??=)`)
- Task/design: `Design: <topic>` or plain description (e.g. `Design: _ljs_has_property cannot follow function-based __index`)
