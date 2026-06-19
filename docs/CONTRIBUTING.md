# Contributing to ljs

## Commit conventions

Small atomic commits — one logical change per commit. Every commit should leave the tree in a passing state (`just test` green).

- Commit after each file is created or modified — do not batch commits
- Add specific files only — never `git add -A` or `git add .`
- Use conventional commit messages: `feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`
- If a file is gitignored, do NOT force-commit it

Example workflow for a new feature:
```
git commit -m "test(parser): add tests for foo expressions"
git commit -m "feat(parser): parse foo expressions"
git commit -m "test(transpile): add tests for foo transpilation"
git commit -m "feat(transpile): transpile foo expressions"
```

## Running tests

```sh
just test                          # ljs suite only (default)
just test --suite=test262          # test262 conformance suite
just test --suite=ljs,test262      # both suites (union)
```

All tests must pass (exit code 0). Runs natively parallel across `--jobs` lanes
(OS threads, default: 4); each work item runs in its own lane (fresh Lua state)
for isolation. A per-item hang watchdog cancels any spec that runs longer than
`--timeout` (default: 300s); the cancelled item yields one synthetic `<hang>`
ERROR record and the run continues with the remaining items.

`just test` requires **Lua Lanes 4.0.0** (used by the lanes-based dispatcher).
The runner uses 4.0.0's API (`lanes.linda{ name=… }`, `lanes.gen("*", …)`);
published 3.17.2 is incompatible. 4.0.0 isn't on the luarocks manifest yet —
install it from the `v4.0.0` tag:

```sh
luarocks install https://raw.githubusercontent.com/LuaLanes/lanes/v4.0.0/lanes-4.0.0-0.rockspec CC=g++ LD=g++ CFLAGS="-O2 -fPIC -std=c++20"
```

`CC=g++` compiles the C++20 source; `LD=g++` links via g++ so libstdc++ is
pulled in (luarocks defaults `LD=gcc`, which omits it and produces a `.so`
with unresolved C++ ABI symbols). The rockspec omits both, so they must be
supplied on the command line.

### Parallelism and isolation

The runner uses Lua Lanes: each work item runs in its own lane (a fresh Lua
state) sharing one OS process with the parent and all sibling lanes. Two
consequences for spec authors:

- **Do not call `os.exit(N)` from a spec or transpiled-JS body.** Under the old
  per-process worker pool, `os.exit` killed only the worker subprocess and the
  parent synthesised one ERROR record; the run continued. Under lanes, `os.exit`
  terminates the **entire process** — every lane plus the parent — with no
  summary line and exit code `N`. There is no per-lane containment for it. Use
  `error()`/assertions to signal failure instead.
- **Ctrl+C** stops the run cleanly: the parent cancels outstanding lanes and
  exits; nothing is left orphaned.

### Selectors

```sh
just test --suite=ljs             # only the ljs spec suite (explicit)
just test --suite=test262         # only test262
just test --suite=ljs,test262     # both suites (union)
just test --tags=Math             # tag selection (comma = OR, repeat = AND)
just test --exclude-tags=slow
just test --filter=parser         # Lua pattern on work-item id (file/test path)
just test --filter-out=runner
just test --jobs=1                # serialize (identical output to --jobs=N)
just test --list                  # print discovered work-item ids, no run
```

`--filter` is a Lua pattern matched on the work-item id: the spec file path for
ljs (e.g. `test/parser/expressions_spec.lua`) or the test262 relative path.
Hyphens in patterns must be escaped as `%-`.

Output is one line per test, prefixed `PASS`/`FAIL`/`SKIP`/`ERROR`. Group
failures with `grep '^FAIL'`. A summary line (`N passed, M failed, X errored,
Y skipped  (ran in Ts)`) is emitted at the end; CI parses it for the test-count
badge.

### test262

test262 is an external ECMAScript conformance suite checked in as a git
submodule (~1.5 GB). You are encouraged to run test262 when making changes that
affect JavaScript semantics, but because the full suite takes **hours** to run,
narrow your focus:

```sh
git submodule update --init                                    # first-time checkout
just test --suite=test262 --tags=Math                          # by feature tag
just test --suite=test262 --filter=for-in                      # by path pattern
just test --suite=test262 --filter=Array.prototype.slice       # specific tests
just test --suite=test262 --tags=stmt --exclude-tags=annex     # union filters
```

Feature tags are derived from the test path (e.g. `#Math`, `#for-in`, `#stmt`)
and listed as `#tag` comments within `test/test262/engine.lua`. Combine with
`--exclude-tags` and `--filter` to quickly isolate relevant tests without
running the full suite.

With the submodule absent, `just test` runs the ljs suite only (test262
contributes 0 tests).

## Test structure

Tests live under `test/` organized by module (parser, transpile, codegen). One file per feature, lowercase with underscores. Helpers are in `test/helpers/` — parser utilities (`assert_parse_ok`, `assert_parse_fail`, `assert_parse_error`, `assert_tok`, `assert_tokenize_error`) and transpile utilities (`transpile_ok`, `run_js`).

All parser/transpiler errors are `ParseError` tables with `message` (string), `line` (1-based number), and `col` (1-based number) fields. They have a `__tostring` metamethod for simple printing. Use `ljs.format_error(err, source)` to produce a multi-line terminal display with source context and a caret.

## Adding a new JS feature

Every new JS language feature touches a predictable set of files. Follow this in order:

1. **Parser** — add tokenizer support (new token type or keyword) and/or parser rule (new AST node type or field). Update the JS Subset section in docs/ARCHITECTURE.md.
2. **docs/AST.md** — add or update the node reference. Every node type, field, and edge case must be documented.
3. **Parser tests** — create a new test file in `test/parser/` or add to an existing one (e.g., `test/parser/expressions.lua` for expression-related tests). Use helpers from `test.helpers.parser` like `assert_parse_ok`, `assert_tok`. For AST table construction in tests, use the `A` builder module (`test.helpers.ast`) instead of raw table literals:
   ```lua
   local A = require("test.helpers.ast")
   -- Instead of: { type = "BinaryExpression", operator = "+", left = { type = "Identifier", name = "x" }, ... }
   -- Use:
   A.bin("+", A.id("x"), A.num(1))
   ```
   See `test/helpers/ast.lua` for the full API. Test valid parses (check AST structure), error cases (rejected syntax), and edge cases.
4. **Codegen** — only if the feature needs a new Lua syntax construct that doesn't exist yet (e.g. `repeat...until` for `do...while`). Most features won't need this. If you add a builder, add tests to `test/codegen.lua`.
5. **Transpiler** — add a `gen.NodeType` handler that maps the JS AST to Lua source using `cg.*` calls. Never use raw string concatenation to produce Lua syntax — if codegen doesn't have the right builder, add one (step 4). If the feature needs a runtime helper (like `_ljs_add`), add it to `HELPERS` and register detection in `analyze_node`. If it's a new builtin (like `console.log`), add to `BUILTINS`.
6. **Transpiler tests** — create a new test file in `test/transpile/` or add to an existing one (e.g., `test/transpile/control_flow.lua` for control flow tests). Use helpers from `test.helpers.transpile` like `transpile_ok`, `run_js`. Add unit tests (source → expected Lua) and integration tests (transpile + run the Lua and check output). Test edge cases: empty variants, nesting, interactions with other features.
7. **Run all tests** — `just test`

## LuaDoc conventions

All functions get a `---` doc block.

**AST builders** (simple factory functions) — param/return only, no summary:
```lua
--- @param name (string) Description
--- @return table {type="...", field=value}
local function foo(name, token)
```

**Public API, token stream methods, and parser functions** — summary + param/return:
```lua
--- One-line summary of what the function does.
-- Extended description if needed.
-- @param name (type) Description
-- @return (type) Description
function foo(stream)
```

Rules:
- `@param` always includes type in parentheses: `@param stream (table) ...`
- `@return` includes type: `@return (table|nil) ...` or `@return table {type="..."}`
- Use `---` to start a doc block, `--` for continuation lines
- No comments inside function bodies unless asked

## Error handling

All parser and transpiler errors are `ParseError` tables:

```lua
{
  message = "Expected ';', got '}'",
  line = 5,       -- 1-based
  col = 10,       -- 1-based
}
```

- `tostring(err)` → `"Expected ';', got '}' at line 5, col 10"`
- `ljs.format_error(err, source)` → multi-line output with source line and caret
- `ljs.is_parse_error(val)` → check if a value is a ParseError

Use `assert_parse_error(source, line, col, msg)` to test error positions. Use `assert_parse_fail(source, substr)` for substring-only matching.
