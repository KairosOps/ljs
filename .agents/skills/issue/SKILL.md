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

### Type labels (standard GitHub)

| Label | When |
|-------|------|
| `bug` | Incorrect or missing behaviour |
| `enhancement` | New feature or non-breaking improvement |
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
# Parser bug from test262:
labels: bug, area:parser, test262

# Feature for new stdlib method:
labels: enhancement, area:stdlib

# Architecture discussion about scoping:
labels: architecture, area:scoping
```

## Issue title conventions

- Bug: `bug: <concise description>` (e.g. `bug: switch case lexical scoping — let/const not block-scoped`)
- Feature: `feat: <concise description>` (e.g. `feat: logical assignment operators (&&=, ||=, ??=)`)
- Task/design: `Design: <topic>` or plain description (e.g. `Design: _ljs_has_property cannot follow function-based __index`)
