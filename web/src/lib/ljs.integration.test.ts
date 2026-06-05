import { describe, it, expect, beforeAll } from "vitest";
import { WasmoonAdapter } from "./wasmoon-adapter";

describe("wasmoon integration", () => {
  let adapter: WasmoonAdapter;

  beforeAll(() => {
    adapter = new WasmoonAdapter();
  });

  describe("emit", () => {
    it("transpiles a simple let declaration", async () => {
      await adapter.setGlobal("__ljs_input", "let x = 42;");
      const result = (await adapter.eval(`
        local ljs = require("ljs")
        local ast, err = ljs.parse(__ljs_input)
        if not ast then
          return { code = nil, error = { message = err.message, line = err.line, col = err.col } }
        end
        return { code = ljs.emit(ast) }
      `)) as Record<string, unknown>;
      expect(result.code).toContain("local x");
    });

    it("transpiles a function with console.log", async () => {
      const source = `function greet(name) {
  return "Hello, " + name + "!";
}
console.log(greet("world"));
`;
      await adapter.setGlobal("__ljs_input", source);
      const result = (await adapter.eval(`
        local ljs = require("ljs")
        local ast, err = ljs.parse(__ljs_input)
        if not ast then
          return { code = nil, error = { message = err.message, line = err.line, col = err.col } }
        end
        return { code = ljs.emit(ast) }
      `)) as Record<string, unknown>;
      expect(result.code).toBeTruthy();
    });

    it("returns parse error for invalid syntax", async () => {
      await adapter.setGlobal("__ljs_input", "let x = ;");
      const result = (await adapter.eval(`
        local ljs = require("ljs")
        local ast, err = ljs.parse(__ljs_input)
        if not ast then
          return { code = nil, error = { message = err.message, line = err.line, col = err.col } }
        end
        return { code = ljs.emit(ast) }
      `)) as Record<string, unknown>;
      expect(result.code).toBeNull();
      expect(result.error).toBeTruthy();
    });
  });

  describe("transpile", () => {
    it("transpiles let to valid Lua", async () => {
      await adapter.setGlobal("__ljs_input", "let x = 1;");
      const result = (await adapter.eval(`
        local ljs = require("ljs")
        local code, err = ljs.transpile(__ljs_input)
        if code then
          return { code = code }
        else
          return { code = nil, error = { message = err.message, line = err.line, col = err.col } }
        end
      `)) as Record<string, unknown>;
      expect(result.code).toContain("local x");
    });

    it("produces loadable Lua for arithmetic", async () => {
      await adapter.setGlobal("__ljs_input", "let y = 1 + 2;");
      const result = (await adapter.eval(`
        local ljs = require("ljs")
        return { code = ljs.transpile(__ljs_input) }
      `)) as Record<string, unknown>;
      const lua = String(result.code);
      await expect(adapter.eval(lua)).resolves.toBeDefined();
    });
  });

  describe("run", () => {
    it("executes console.log and captures output", async () => {
      const logs = await adapter.overridePrint();
      await adapter.setGlobal("__ljs_input", 'console.log("hello");');
      await adapter.eval(`
        local ljs = require("ljs")
        ljs.run(__ljs_input)
      `);
      expect(logs).toContain("hello");
    });

    it("executes arithmetic and prints result", async () => {
      const logs = await adapter.overridePrint();
      await adapter.setGlobal("__ljs_input", "console.log(1 + 2);");
      await adapter.eval(`
        local ljs = require("ljs")
        ljs.run(__ljs_input)
      `);
      expect(logs).toContain("3");
    });

    it("executes a function call", async () => {
      const logs = await adapter.overridePrint();
      const source = `function add(a, b) {
  return a + b;
}
console.log(add(10, 20));
`;
      await adapter.setGlobal("__ljs_input", source);
      await adapter.eval(`
        local ljs = require("ljs")
        ljs.run(__ljs_input)
      `);
      expect(logs).toContain("30");
    });
  });

  describe("preamble", () => {
    it("returns a non-empty string", async () => {
      const result = await adapter.eval(`return require("ljs").preamble()`);
      expect(String(result).length).toBeGreaterThan(0);
    });
  });
});
