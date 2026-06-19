# ljs - Lua JS Toolkit

We are in https://github.com/podikoglou/ljs

Lua libraries that parse a well-defined subset of JavaScript into a Lua table-based AST and transpile it to Lua source code. Lua 5.2+ (uses `goto` in generated code), 2-space indents, snake_case internals, no external dependencies.

Source is in `src/ljs/` with hierarchical module names (`ljs.parser`, `ljs.codegen`, `ljs.transpile`). Runtime templates in `src/ljs/runtime/`. Rockspec in `rockspec/`.

This is a ~16k line codebase. No need for subagents or careful file loading — just read the relevant file, make the change, run the tests.

Tests: `just test` (ljs suite, default). `just test --suite=test262` for conformance. See docs/CONTRIBUTING.md for selectors.

## Git Flow
- `develop` is the default branch — branch off it for all work
- `main` only receives merges from `develop`
- Always create PRs targeting `develop`
- When starting work: `git checkout develop && git pull && git checkout -b <branch>`
- Tests run on `pre-push`, not `pre-commit` — commit freely, CI catches failures
- Small atomic commits — one logical change per commit, conventional messages (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`)

## Issues

Load the `issue` skill for issue creation with label conventions and templates.

For conventions, testing, and tooling, see docs/CONTRIBUTING.md
For architecture and layer boundaries, see docs/ARCHITECTURE.md
For AST node reference, see docs/AST.md
