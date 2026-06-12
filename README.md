# ljs

![CI](https://github.com/podikoglou/ljs/actions/workflows/ci.yml/badge.svg?branch=develop)
![tests](https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/podikoglou/b09d93dbfcbd7570565f5702d4f57412/raw/tests.json)

Run JavaScript in Lua. Parses JS, transpiles to Lua source, and executes it — no external dependencies, Lua 5.2+.

```lua
local ljs = require("ljs")

-- compile JS to a callable Lua function
local fn = ljs.load("[1,2,3].map(x => x * 2)")
local doubled = fn()             -- → { 2, 4, 6 }

-- under the hood, that JS becomes:
-- _ljs_call_member(_ljs_arr_lit(1, 2, 3), "map", _ljs_arrow_fn(function(_ljs_this, x)
--   if x == nil then
--     x = _ljs_undefined
--   end
--   return _ljs_mul(x, 2)
-- end, nil, 1))
-- (preceded by a ~6.5k-line preamble that provides JS runtime semantics)
```

## Install

```sh
git clone https://github.com/podikoglou/ljs.git
cd ljs && just install
```

## API

```lua
local ljs = require("ljs")

-- tokenize
local tokens, err = ljs.tokenize("let x = 42;")

-- parse to AST
local ast, err = ljs.parse("let x = 42;")

-- transpile to lua source
local code, err = ljs.transpile("let x = 42;")

-- compile to callable lua function
local fn, err = ljs.load("function add(a,b) { return a + b; }; add")
local add = fn()
print(add(3, 4))  -- → 7

-- transpile + execute
local result = ljs.run("let x = 5; x * 2")  -- → 10
```

Lower-level modules available for advanced use:

```lua
local parser    = require("ljs.parser")
local codegen   = require("ljs.codegen")
local transpile = require("ljs.transpile")
```

## JS subset

**Variables:** `let`, `const`, `var`

**Types:** numbers, strings, booleans, `null`, `undefined`, objects, arrays

**Literals:** template literals (`${}`), escape sequences (`\xHH`, `\uXXXX`, `\u{X...}`, `\0`), octal escapes (sloppy mode), scientific notation

**Operators:** arithmetic, comparison, logical, loose equality (`==`/`!=`), strict equality, bitwise (`& | ^ << >> >>>`), ternary, `in`, `instanceof`, `typeof`, `delete`, `new`, compound assignment, update (`++`/`--`)

**Control flow:** `if`/`else`, `while`, `do...while`, `for`, `for...in`, `for...of`, `switch`/`case`, `break`, `continue`, `return`, `throw`, `try`/`catch`/`finally`

**Functions:** declarations, expressions, arrow functions, `this` with correct lexical binding, rest parameters, default parameters

**Syntax:** destructuring (arrays, objects, nesting, defaults, rest), spread in arrays and function calls, string spread

**OOP:** `class` with `extends`, `super()`, `super.method()`, `static` methods, constructors, prototype chain, `Object.create`, `Object.prototype.toString`/`hasOwnProperty`/`valueOf`

**Built-ins:** `console.log`/`error`/`warn`/`info`, `typeof`, `instanceof`, `delete`, `parseInt`, `parseFloat`, `isNaN`, `isFinite`, `NaN`, `Infinity`

**Runtime globals:** `Math` (constants + methods), `JSON.parse`/`stringify`, `Error`/`TypeError`/`RangeError`/`SyntaxError`/`ReferenceError`, `Array.isArray`/`from`/`of`, `Array.prototype.push`/`pop`/`map`/`join`/`toString`, `String.fromCharCode`, `String.prototype.charCodeAt`, `Function.prototype.call`/`apply`/`toString`

## Error handling

All functions return `result, err`. Check `err ~= nil` for failures.

```lua
local ast, err = ljs.parse("let = bad;")
if err then
  print(ljs.format_error(err, "let = bad;"))
end
-- Expected Identifier, got =
--     |
-- 1 | let = bad;
--     |     ^
```

## CLI tools

After installing with `just install`, the CLI tools are available on your PATH:

```sh
# dump AST as JSON
parser-dump file.js
cat file.js | parser-dump

# dump transpiled lua
transpile-dump file.js
cat file.js | transpile-dump
```

For development, you can also invoke them directly:

```sh
# without installation
lua src/ljs/parser_dump.lua file.js
lua src/ljs/transpile_dump.lua file.js
```

## Development

```sh
just test    # run tests
just lint    # lua-language-server check
just rock    # local luarocks install
just pack    # create .rock file
```

## License

MIT
