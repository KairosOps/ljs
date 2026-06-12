set shell := ["bash", "-euo", "pipefail", "-c"]

_rockspec := "rockspec/ljs-0.6.1-1.rockspec"

# List available recipes
default:
  @just --list

# Run all Lua tests
test *ARGS:
  @LUA_PATH="src/?.lua;${LUA_PATH:-};" busted --output=gtest test/ {{ ARGS }}

# Run lua-language-server type checking
lint:
  lua-language-server --check . 2>&1

# Build and install the rock locally
rock:
  @luarocks make --local {{ _rockspec }}

# Create a rock archive
pack:
  @luarocks pack {{ _rockspec }}

# Install (alias for rock)
install: rock

# Uninstall the rock
uninstall:
  @luarocks remove ljs

# Run test262 conformance suite (custom runner)
test262 *ARGS:
  @LUA_PATH="src/?.lua;test/?.lua;${LUA_PATH:-};" lua test/test262_runner.lua {{ ARGS }}

# Run test262 via busted (legacy, for comparison)
test262-busted *ARGS:
  @LUA_PATH="src/?.lua;test/?.lua;${LUA_PATH:-};" busted --output=gtest --helper=test/test262_helper.lua --pattern=never {{ ARGS }}

# Generate examples
examples:
  @LUA_PATH="src/?.lua;${LUA_PATH:-};" lua scripts/gen_examples.lua
