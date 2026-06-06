local busted = require("busted")
local runner = require("test.test262.runner")

local test262_dir = "test262"

busted.describe("test262", function()
  for _, suite in ipairs(runner.SUITES) do
    local label = suite:gsub("^test/", "")
    busted.describe(label, function()
      local tests = runner.discover_tests(test262_dir, suite)
      for _, test in ipairs(tests) do
        busted.it(test.rel, function()
          local status, detail = runner.run_single_test(test262_dir, test)
          if status == "skip" then
            busted.pending(detail or "skipped")
          elseif status == "pass" then
            return
          elseif status == "error" then
            error(detail or "load error")
          else
            busted.assert(false, detail or status)
          end
        end)
      end
    end)
  end
end)
