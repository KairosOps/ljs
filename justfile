set shell := ["bash", "-euo", "pipefail", "-c"]

_rockspec := "rockspec/ljs-0.6.1-1.rockspec"

# List available recipes
default:
  @just --list

# Run all tests (ljs + test262), natively parallel. Selectors pass through.
test *ARGS:
  @LUA_PATH="src/?.lua;test/?.lua;runner/?.lua;${LUA_PATH:-};" lua bin/runner {{ ARGS }}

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

# Generate examples
examples:
  @LUA_PATH="src/?.lua;${LUA_PATH:-};" lua scripts/gen_examples.lua
