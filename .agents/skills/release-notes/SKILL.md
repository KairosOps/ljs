---
name: release-notes
description: Draft user-facing release notes for ljs. Use when the user says "write release notes", "draft changelog", or when the release skill needs notes before creating a GitHub release.
---

# Release Notes

## Audience

**Potential users**, not contributors. They want to know what JS features now work, what APIs are available, and what bugs are fixed. They do not care about internal architecture, issue numbers, refactoring details, or how something was implemented.

## Voice

Terse. Say what changed, not how. No "we added", no "this PR implements". Just state the feature or fix.

## Gathering changes

1. `git log v<PREV>..HEAD --oneline --merges` — list all merged PRs
2. `gh release view v<PREV>` — check previous release for format consistency
3. Categorize every PR into: new features, spec compliance fixes, performance, documentation
4. Group features by subsystem (Runtime, Language, Scoping, etc.)

## Format

```
## v<X.Y.Z>

<N> commits, <M> merged PRs, <T> tests passing.

### New features

#### <Subsystem>
- **`Thing`** — one-line description of what it does

### Spec compliance

- Human-readable description of what was fixed (no issue numbers)

### Performance

- Brief description of optimization

### Commits: <N> | PRs: <M> | Tests: <T>
```

## Rules

- **No issue/PR numbers** — users don't care
- **No internal architecture** — no "extracted into module", "refactored pipeline", "new ljs.scope module"
- **No implementation details** — no "via debug.traceback", "using Lua metatables"
- **Group by user-visible theme**, not by PR — related changes merge into one bullet
- **Bold the API name** — `**`Date.now()`**`, `**Object.freeze()`**`
- **Spec compliance section** — list what behavior changed, phrased as what now works correctly
- **Subsystem headers** — only when there are 3+ items in a category; otherwise skip the sub-header
- **One line per item** — if you need two lines, merge related items
- **Count line at the bottom** — commits, PRs, tests
- **Match the style of previous releases** — read the last 1-2 releases for cadence

## Before publishing

Present draft to user for approval. Do not proceed with the release until approved.
