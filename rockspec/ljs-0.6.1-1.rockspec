package = "ljs"
version = "0.6.1-1"
rockspec_format = "3.0"
  
source = {
  url = "git://github.com/podikoglou/ljs.git",
  tag = "v0.6.1",
}

description = {
  summary = "Parse, transpile, and run JavaScript subsets in Lua",
  detailed = [[
    ljs provides Lua libraries that parse a well-defined subset of JavaScript
    into a Lua table-based AST and transpile it to Lua source code.
    Includes a tokenizer, parser, codegen, and runtime polyfills.
  ]],
  homepage = "https://github.com/podikoglou/ljs",
  license = "MIT",
}

dependencies = {
  "lua >= 5.2",
}

test_dependencies = {
  "busted >= 2.0",
  "luassert",
  "lanes >= 4.0",
}

build = {
  type = "builtin",
  modules = {
    ["ljs"] = "src/ljs.lua",
    ["ljs.ast"] = "src/ljs/ast.lua",
    ["ljs.codegen"] = "src/ljs/codegen.lua",
    ["ljs.tokenizer"] = "src/ljs/tokenizer.lua",
    ["ljs.parser"] = "src/ljs/parser.lua",
    ["ljs.transpile"] = "src/ljs/transpile.lua",
    ["ljs.control_flow"] = "src/ljs/control_flow.lua",
    ["ljs.scope"] = "src/ljs/scope.lua",
    ["ljs.analysis"] = "src/ljs/analysis.lua",
    ["ljs.utf8"] = "src/ljs/utf8.lua",
    ["ljs.parser_dump"] = "src/ljs/parser_dump.lua",
    ["ljs.transpile_dump"] = "src/ljs/transpile_dump.lua",
    ["ljs.runtime.proto"] = "src/ljs/runtime/proto.lua",
    ["ljs.runtime.console"] = "src/ljs/runtime/console.lua",
    ["ljs.runtime.object"] = "src/ljs/runtime/object.lua",
    ["ljs.runtime.function"] = "src/ljs/runtime/function.lua",
    ["ljs.runtime.array"] = "src/ljs/runtime/array.lua",
    ["ljs.runtime.boolean"] = "src/ljs/runtime/boolean.lua",
    ["ljs.runtime.date"] = "src/ljs/runtime/date.lua",
    ["ljs.runtime.error"] = "src/ljs/runtime/error.lua",
    ["ljs.runtime.globals"] = "src/ljs/runtime/globals.lua",
    ["ljs.runtime.json"] = "src/ljs/runtime/json.lua",
    ["ljs.runtime.json_lib"] = "src/ljs/runtime/json_lib.lua",
    ["ljs.runtime.math"] = "src/ljs/runtime/math.lua",
    ["ljs.runtime.number"] = "src/ljs/runtime/number.lua",
    ["ljs.runtime.number_tostring"] = "src/ljs/runtime/number_tostring.lua",
    ["ljs.runtime.object_tostring"] = "src/ljs/runtime/object_tostring.lua",
    ["ljs.runtime.string"] = "src/ljs/runtime/string.lua",
    ["ljs.runtime.symbol"] = "src/ljs/runtime/symbol.lua",
    ["ljs.runtime.helpers.arguments"] = "src/ljs/runtime/helpers/arguments.lua",
    ["ljs.runtime.helpers.arithmetic"] = "src/ljs/runtime/helpers/arithmetic.lua",
    ["ljs.runtime.helpers.bitwise"] = "src/ljs/runtime/helpers/bitwise.lua",
    ["ljs.runtime.helpers.call"] = "src/ljs/runtime/helpers/call.lua",
    ["ljs.runtime.helpers.coerce"] = "src/ljs/runtime/helpers/coerce.lua",
    ["ljs.runtime.helpers.comparison"] = "src/ljs/runtime/helpers/comparison.lua",
    ["ljs.runtime.helpers.construct"] = "src/ljs/runtime/helpers/construct.lua",
    ["ljs.runtime.helpers.errors"] = "src/ljs/runtime/helpers/errors.lua",
    ["ljs.runtime.helpers.function_wrap"] = "src/ljs/runtime/helpers/function_wrap.lua",
    ["ljs.runtime.helpers.instanceof"] = "src/ljs/runtime/helpers/instanceof.lua",
    ["ljs.runtime.helpers.introspect"] = "src/ljs/runtime/helpers/introspect.lua",
    ["ljs.runtime.helpers.iteration"] = "src/ljs/runtime/helpers/iteration.lua",
    ["ljs.runtime.helpers.property"] = "src/ljs/runtime/helpers/property.lua",
    ["ljs.runtime.helpers.prototype"] = "src/ljs/runtime/helpers/prototype.lua",
    ["ljs.runtime.helpers.regexp"] = "src/ljs/runtime/helpers/regexp.lua",
    ["ljs.runtime.helpers.stack"] = "src/ljs/runtime/helpers/stack.lua",
    ["ljs.runtime.helpers.super"] = "src/ljs/runtime/helpers/super.lua",
    ["ljs.runtime.helpers.to_primitive"] = "src/ljs/runtime/helpers/to_primitive.lua",
    ["ljs.runtime.helpers.type_check"] = "src/ljs/runtime/helpers/type_check.lua",
  },
  install = {
    bin = {
      ["parser-dump"] = "bin/parser-dump",
      ["transpile-dump"] = "bin/transpile-dump",
    }
  }
}
