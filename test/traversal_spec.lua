-- Unit tests for the shared AST traversal engine (ljs.traversal).
--
-- These tests use hand-built AST tables (no parser dependency) so the engine's
-- boundary rules — property-key skipping, depth-first pre-order, the `descend`
-- barrier hook, early-exit, and the `transform` rebuild — are exercised in
-- isolation.
local traversal = require("ljs.traversal")

local function id(name)
  return { type = "Identifier", name = name, line = 0, col = 0 }
end

local function member(object, property, computed)
  return {
    type = "MemberExpression",
    object = object,
    property = property,
    computed = computed,
    line = 0,
    col = 0,
  }
end

local function prop(key, value, computed)
  return {
    type = "Property",
    key = key,
    value = value,
    computed = computed and true or false,
    shorthand = false,
    line = 0,
    col = 0,
  }
end

local function contains(list, value)
  for _, v in ipairs(list) do
    if v == value then
      return true
    end
  end
  return false
end

-- Order-insensitive comparison for visit-order assertions: `pairs` iteration
-- over sibling string-keyed fields is not order-stable across Lua VM
-- invocations, so multi-field cases are compared as sorted lists.
local function sorted(t)
  table.sort(t)
  return t
end

describe("ljs.traversal engine", function()
  describe("walk", function()
    it("visits all nodes depth-first pre-order", function()
      local tree = {
        type = "Program",
        body = {
          {
            type = "ExpressionStatement",
            expression = id("x"),
          },
        },
      }
      local seen = {}
      traversal.walk(tree, function(n)
        seen[#seen + 1] = n.type
      end)
      -- Program → ExpressionStatement (array expanded) → Identifier
      assert.are.same({ "Program", "ExpressionStatement", "Identifier" }, seen)
    end)

    it("expands array-valued fields into their elements", function()
      local tree = {
        type = "BlockStatement",
        body = { id("a"), id("b"), id("c") },
      }
      local seen = {}
      traversal.walk(tree, function(n)
        if n.type == "Identifier" then
          seen[#seen + 1] = n.name
        end
      end)
      assert.are.same({ "a", "b", "c" }, seen)
    end)

    it("halts the entire walk when visit returns truthy", function()
      local tree = {
        type = "Program",
        body = {
          { type = "ExpressionStatement", expression = id("stop") },
          { type = "ExpressionStatement", expression = id("after") },
        },
      }
      local seen_names = {}
      traversal.walk(tree, function(n)
        if n.type == "Identifier" then
          seen_names[#seen_names + 1] = n.name
          if n.name == "stop" then
            return true
          end
        end
      end)
      assert.are.same({ "stop" }, seen_names)
    end)

    it("descend returning false still visits the node but skips its children", function()
      local tree = {
        type = "Program",
        body = {
          {
            type = "FunctionDeclaration",
            name = "f",
            params = {},
            body = { type = "BlockStatement", body = { id("hidden") } },
          },
        },
      }
      local seen = {}
      traversal.walk(tree, function(n)
        seen[#seen + 1] = n.type
      end, {
        descend = function(n)
          return n.type ~= "FunctionDeclaration"
        end,
      })
      -- FunctionDeclaration is visited, but 'hidden' inside its body is not.
      assert.is_true(contains(seen, "FunctionDeclaration"))
      assert.is_false(contains(seen, "Identifier"))
    end)

    it("does not recurse into non-computed MemberExpression.property", function()
      local tree = member(id("obj"), id("x"), false)
      local seen = {}
      traversal.walk(tree, function(n)
        if n.type == "Identifier" then
          seen[#seen + 1] = n.name
        end
      end)
      assert.are.same({ "obj" }, seen)
    end)

    it("recurses into computed MemberExpression.property", function()
      local tree = member(id("obj"), id("x"), true)
      local seen = {}
      traversal.walk(tree, function(n)
        if n.type == "Identifier" then
          seen[#seen + 1] = n.name
        end
      end)
      -- computed key is a reference; both visited (order not guaranteed)
      assert.are.same(sorted({ "obj", "x" }), sorted(seen))
    end)

    it("does not recurse into non-computed Property.key", function()
      local tree = prop(id("k"), id("v"), false)
      local seen = {}
      traversal.walk(tree, function(n)
        if n.type == "Identifier" then
          seen[#seen + 1] = n.name
        end
      end)
      assert.are.same({ "v" }, seen)
    end)

    it("recurses into computed Property.key", function()
      local tree = prop(id("k"), id("v"), true)
      local seen = {}
      traversal.walk(tree, function(n)
        if n.type == "Identifier" then
          seen[#seen + 1] = n.name
        end
      end)
      -- computed key is a reference; both visited (order not guaranteed)
      assert.are.same(sorted({ "k", "v" }), sorted(seen))
    end)

    it("threads an incrementing depth through ctx", function()
      local tree = {
        type = "Program",
        body = {
          { type = "BlockStatement", body = { id("deep") } },
        },
      }
      local depths = {}
      traversal.walk(tree, function(n, ctx)
        depths[n.type] = ctx.depth
      end)
      assert.are.equal(0, depths.Program)
      assert.are.equal(1, depths.BlockStatement)
      assert.are.equal(2, depths.Identifier)
    end)

    it("threads a parent pointer through ctx", function()
      local inner = id("x")
      local tree = {
        type = "Program",
        body = { { type = "ExpressionStatement", expression = inner } },
      }
      local captured
      traversal.walk(tree, function(n, ctx)
        if n == inner then
          captured = ctx.parent
        end
      end)
      assert.is_not_nil(captured)
      assert.are.equal("ExpressionStatement", captured.type)
    end)

    it("honours the children override when it returns non-nil", function()
      local body = { type = "BlockStatement", body = { id("kept") } }
      local param = id("shadowed")
      local clause = { type = "CatchClause", param = param, body = body }
      local seen = {}
      traversal.walk(clause, function(n)
        if n.type == "Identifier" then
          seen[#seen + 1] = n.name
        end
      end, {
        children = function(n)
          if n.type == "CatchClause" then
            return { n.body }
          end
          return nil
        end,
      })
      assert.are.same({ "kept" }, seen)
    end)

    it("ignores non-table leaves", function()
      local tree = {
        type = "NumberLiteral",
        value = 42,
        line = 1,
        col = 2,
      }
      local count = 0
      traversal.walk(tree, function()
        count = count + 1
      end)
      assert.are.equal(1, count)
    end)

    it("propagates ctx state into a subtree without leaking to siblings", function()
      -- visit marks a Container's subtree; a sibling Identifier must NOT inherit.
      local tree = {
        type = "Program",
        body = {
          { type = "Container", child = id("inside") },
          id("sibling"),
        },
      }
      local marked = {}
      traversal.walk(tree, function(n, ctx)
        if n.type == "Container" then
          ctx.marked = true
        end
        if n.type == "Identifier" then
          marked[n.name] = ctx.marked
        end
      end)
      assert.is_truthy(marked["inside"])
      assert.is_nil(marked["sibling"])
    end)
  end)

  describe("transform", function()
    it("returns a structurally-equal copy when xform returns nil", function()
      local tree = {
        type = "Program",
        body = {
          { type = "ExpressionStatement", expression = id("x") },
        },
      }
      local copy = traversal.transform(tree, function()
        return nil
      end)
      assert.are_not.equal(tree, copy)
      assert.are.same(tree, copy)
    end)

    it("does not mutate the original tree", function()
      local inner = id("x")
      local tree = { type = "Wrapper", child = inner }
      traversal.transform(tree, function()
        return nil
      end)
      assert.are.equal(inner, tree.child)
    end)

    it("replaces a node when xform returns a replacement", function()
      local tree = {
        type = "Program",
        body = {
          { type = "ExpressionStatement", expression = id("x") },
        },
      }
      local replacement = id("y")
      local copy = traversal.transform(tree, function(n)
        if n.type == "Identifier" and n.name == "x" then
          return replacement
        end
        return nil
      end)
      assert.are.equal(replacement, copy.body[1].expression)
    end)

    it("does not descend into a replaced node", function()
      local nested = id("nested")
      local target = { type = "Container", child = nested }
      local tree = { type = "Program", body = { target } }
      local visited_names = {}
      local replacement = { type = "Container", child = id("other") }
      local copy = traversal.transform(tree, function(n)
        if n.type == "Identifier" then
          visited_names[#visited_names + 1] = n.name
        end
        if n == target then
          return replacement
        end
        return nil
      end)
      -- 'nested' (inside the replaced target) is never visited
      assert.is_false(contains(visited_names, "nested"))
      assert.are.equal(replacement, copy.body[1])
    end)

    it("respects the descend barrier (returns the node unchanged)", function()
      local inner = id("transform_me")
      local fn_node = {
        type = "FunctionDeclaration",
        name = "f",
        params = {},
        body = { type = "BlockStatement", body = { inner } },
      }
      local copy = traversal.transform(fn_node, function(n)
        if n.type == "Identifier" then
          return id("changed")
        end
        return nil
      end, {
        descend = function(n)
          return n.type ~= "FunctionDeclaration"
        end,
      })
      -- barrier: function returned unchanged, inner not transformed
      assert.are.equal(fn_node, copy)
    end)

    it("skips non-computed property keys but transforms values", function()
      local tree = {
        type = "ObjectExpression",
        properties = { prop(id("k"), id("v"), false) },
      }
      local copy = traversal.transform(tree, function(n)
        if n.type == "Identifier" and n.name == "v" then
          return id("V")
        end
        return nil
      end)
      local p = copy.properties[1]
      assert.are.equal("k", p.key.name) -- key untouched
      assert.are.equal("V", p.value.name) -- value transformed
    end)

    it("threads in_switch-style state via ctx without leaking to siblings", function()
      local switch = {
        type = "SwitchStatement",
        discriminant = id("d"),
        cases = {},
      }
      local tree = { type = "Program", body = { switch, id("sib") } }

      local in_switch_for = {}
      traversal.transform(tree, function(n, ctx)
        if n.type == "SwitchStatement" then
          ctx.in_switch = true
        end
        if n.type == "Identifier" then
          in_switch_for[n.name] = ctx.in_switch
        end
        return nil
      end)
      assert.is_truthy(in_switch_for["d"]) -- discriminant inside switch
      assert.is_nil(in_switch_for["sib"]) -- sibling NOT in switch
    end)
  end)
end)
