import { LuaFactory, type LuaEngine } from "wasmoon";

import ljsSource from "@ljs/src/ljs.lua?raw";
import ljsAstSource from "@ljs/src/ljs/ast.lua?raw";
import ljsTokenizerSource from "@ljs/src/ljs/tokenizer.lua?raw";
import ljsParserSource from "@ljs/src/ljs/parser.lua?raw";
import ljsTranspileSource from "@ljs/src/ljs/transpile.lua?raw";
import ljsCodegenSource from "@ljs/src/ljs/codegen.lua?raw";
import ljsControlFlowSource from "@ljs/src/ljs/control_flow.lua?raw";
import ljsScopeSource from "@ljs/src/ljs/scope.lua?raw";
import ljsAnalysisSource from "@ljs/src/ljs/analysis.lua?raw";
import ljsUtf8Source from "@ljs/src/ljs/utf8.lua?raw";
import runtimeArraySource from "@ljs/src/ljs/runtime/array.lua?raw";
import runtimeHelpersArgumentsSource from "@ljs/src/ljs/runtime/helpers/arguments.lua?raw";
import runtimeHelpersArithmeticSource from "@ljs/src/ljs/runtime/helpers/arithmetic.lua?raw";
import runtimeHelpersBitwiseSource from "@ljs/src/ljs/runtime/helpers/bitwise.lua?raw";
import runtimeHelpersCallSource from "@ljs/src/ljs/runtime/helpers/call.lua?raw";
import runtimeHelpersCoerceSource from "@ljs/src/ljs/runtime/helpers/coerce.lua?raw";
import runtimeHelpersComparisonSource from "@ljs/src/ljs/runtime/helpers/comparison.lua?raw";
import runtimeHelpersConstructSource from "@ljs/src/ljs/runtime/helpers/construct.lua?raw";
import runtimeHelpersErrorsSource from "@ljs/src/ljs/runtime/helpers/errors.lua?raw";
import runtimeHelpersFunctionWrapSource from "@ljs/src/ljs/runtime/helpers/function_wrap.lua?raw";
import runtimeHelpersInstanceofSource from "@ljs/src/ljs/runtime/helpers/instanceof.lua?raw";
import runtimeHelpersIntrospectSource from "@ljs/src/ljs/runtime/helpers/introspect.lua?raw";
import runtimeHelpersIterationSource from "@ljs/src/ljs/runtime/helpers/iteration.lua?raw";
import runtimeHelpersPropertySource from "@ljs/src/ljs/runtime/helpers/property.lua?raw";
import runtimeHelpersPrototypeSource from "@ljs/src/ljs/runtime/helpers/prototype.lua?raw";
import runtimeHelpersRegexpSource from "@ljs/src/ljs/runtime/helpers/regexp.lua?raw";
import runtimeHelpersSuperSource from "@ljs/src/ljs/runtime/helpers/super.lua?raw";
import runtimeHelpersToPrimitiveSource from "@ljs/src/ljs/runtime/helpers/to_primitive.lua?raw";
import runtimeHelpersTypeCheckSource from "@ljs/src/ljs/runtime/helpers/type_check.lua?raw";
import runtimeHelpersStackSource from "@ljs/src/ljs/runtime/helpers/stack.lua?raw";
import runtimeBooleanSource from "@ljs/src/ljs/runtime/boolean.lua?raw";
import runtimeConsoleSource from "@ljs/src/ljs/runtime/console.lua?raw";
import runtimeErrorSource from "@ljs/src/ljs/runtime/error.lua?raw";
import runtimeDateSource from "@ljs/src/ljs/runtime/date.lua?raw";
import runtimeFunctionSource from "@ljs/src/ljs/runtime/function.lua?raw";
import runtimeGlobalsSource from "@ljs/src/ljs/runtime/globals.lua?raw";
import runtimeJsonSource from "@ljs/src/ljs/runtime/json.lua?raw";
import runtimeJsonLibSource from "@ljs/src/ljs/runtime/json_lib.lua?raw";
import runtimeMathSource from "@ljs/src/ljs/runtime/math.lua?raw";
import runtimeNumberSource from "@ljs/src/ljs/runtime/number.lua?raw";
import runtimeObjectSource from "@ljs/src/ljs/runtime/object.lua?raw";
import runtimeProtoSource from "@ljs/src/ljs/runtime/proto.lua?raw";
import runtimeStringSource from "@ljs/src/ljs/runtime/string.lua?raw";
import runtimeSymbolSource from "@ljs/src/ljs/runtime/symbol.lua?raw";
import runtimeNumberTostringSource from "@ljs/src/ljs/runtime/number_tostring.lua?raw";
import runtimeObjectTostringSource from "@ljs/src/ljs/runtime/object_tostring.lua?raw";

import type { LuaVM } from "./ljs-core";

export class WasmoonAdapter implements LuaVM {
  private factory = new LuaFactory();
  private engine: LuaEngine | null = null;

  private async getEngine(): Promise<LuaEngine> {
    if (this.engine) return this.engine;

    const e = await this.factory.createEngine();

    await this.factory.mountFile("ljs.lua", ljsSource);
    await this.factory.mountFile("ljs/ast.lua", ljsAstSource);
    await this.factory.mountFile("ljs/tokenizer.lua", ljsTokenizerSource);
    await this.factory.mountFile("ljs/parser.lua", ljsParserSource);
    await this.factory.mountFile("ljs/transpile.lua", ljsTranspileSource);
    await this.factory.mountFile("ljs/codegen.lua", ljsCodegenSource);
    await this.factory.mountFile("ljs/control_flow.lua", ljsControlFlowSource);
    await this.factory.mountFile("ljs/scope.lua", ljsScopeSource);
    await this.factory.mountFile("ljs/analysis.lua", ljsAnalysisSource);
    await this.factory.mountFile("ljs/utf8.lua", ljsUtf8Source);
    await this.factory.mountFile("ljs/runtime/array.lua", runtimeArraySource);
    await this.factory.mountFile(
      "ljs/runtime/helpers/arguments.lua",
      runtimeHelpersArgumentsSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/arithmetic.lua",
      runtimeHelpersArithmeticSource,
    );
    await this.factory.mountFile("ljs/runtime/helpers/bitwise.lua", runtimeHelpersBitwiseSource);
    await this.factory.mountFile("ljs/runtime/helpers/call.lua", runtimeHelpersCallSource);
    await this.factory.mountFile("ljs/runtime/helpers/coerce.lua", runtimeHelpersCoerceSource);
    await this.factory.mountFile(
      "ljs/runtime/helpers/comparison.lua",
      runtimeHelpersComparisonSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/construct.lua",
      runtimeHelpersConstructSource,
    );
    await this.factory.mountFile("ljs/runtime/helpers/errors.lua", runtimeHelpersErrorsSource);
    await this.factory.mountFile(
      "ljs/runtime/helpers/function_wrap.lua",
      runtimeHelpersFunctionWrapSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/instanceof.lua",
      runtimeHelpersInstanceofSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/introspect.lua",
      runtimeHelpersIntrospectSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/iteration.lua",
      runtimeHelpersIterationSource,
    );
    await this.factory.mountFile("ljs/runtime/helpers/property.lua", runtimeHelpersPropertySource);
    await this.factory.mountFile(
      "ljs/runtime/helpers/prototype.lua",
      runtimeHelpersPrototypeSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/regexp.lua",
      runtimeHelpersRegexpSource,
    );
    await this.factory.mountFile("ljs/runtime/helpers/super.lua", runtimeHelpersSuperSource);
    await this.factory.mountFile(
      "ljs/runtime/helpers/to_primitive.lua",
      runtimeHelpersToPrimitiveSource,
    );
    await this.factory.mountFile(
      "ljs/runtime/helpers/type_check.lua",
      runtimeHelpersTypeCheckSource,
    );
    await this.factory.mountFile("ljs/runtime/helpers/stack.lua", runtimeHelpersStackSource);
    await this.factory.mountFile("ljs/runtime/boolean.lua", runtimeBooleanSource);
    await this.factory.mountFile("ljs/runtime/console.lua", runtimeConsoleSource);
    await this.factory.mountFile("ljs/runtime/error.lua", runtimeErrorSource);
    await this.factory.mountFile("ljs/runtime/date.lua", runtimeDateSource);
    await this.factory.mountFile("ljs/runtime/function.lua", runtimeFunctionSource);
    await this.factory.mountFile("ljs/runtime/globals.lua", runtimeGlobalsSource);
    await this.factory.mountFile("ljs/runtime/json.lua", runtimeJsonSource);
    await this.factory.mountFile("ljs/runtime/json_lib.lua", runtimeJsonLibSource);
    await this.factory.mountFile("ljs/runtime/math.lua", runtimeMathSource);
    await this.factory.mountFile("ljs/runtime/number.lua", runtimeNumberSource);
    await this.factory.mountFile("ljs/runtime/object.lua", runtimeObjectSource);
    await this.factory.mountFile("ljs/runtime/proto.lua", runtimeProtoSource);
    await this.factory.mountFile("ljs/runtime/string.lua", runtimeStringSource);
    await this.factory.mountFile("ljs/runtime/symbol.lua", runtimeSymbolSource);
    await this.factory.mountFile("ljs/runtime/number_tostring.lua", runtimeNumberTostringSource);
    await this.factory.mountFile("ljs/runtime/object_tostring.lua", runtimeObjectTostringSource);

    await e.doString('require("ljs")');

    this.engine = e;
    return this.engine;
  }

  async eval(luaCode: string): Promise<unknown> {
    const e = await this.getEngine();
    return e.doString(luaCode);
  }

  async setGlobal(name: string, value: unknown): Promise<void> {
    const e = await this.getEngine();
    e.global.set(name, value);
  }

  async overridePrint(): Promise<string[]> {
    const e = await this.getEngine();
    const logs: string[] = [];

    e.global.getTable("_G", (index: number) => {
      e.global.setField(index, "print", (...args: unknown[]) => {
        logs.push(args.map((a) => String(a)).join("\t"));
      });
    });

    e.global.set("_ljs_capture_stdout", (data: string) => {
      logs.push(data.replace(/\n$/, ""));
    });

    await e.doString(`
      local capture = _ljs_capture_stdout
      io.stdout = setmetatable({}, {
        __index = {
          write = function(self, ...)
            local parts = {}
            for i = 1, select('#', ...) do
              parts[#parts + 1] = tostring((select(i, ...)))
            end
            capture(table.concat(parts))
            return self
          end,
          close = function() end,
          flush = function() end,
        }
      })
    `);

    return logs;
  }
}
