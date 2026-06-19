set shell := ["bash", "-euo", "pipefail", "-c"]

_rockspec := "rockspec/ljs-0.6.1-1.rockspec"

# List available recipes
default:
  @just --list

# Run ljs test suite (default) or filter with --suite/--tags/--filter.
# To run test262: just test --suite=test262
test *ARGS:
  @LUA_PATH="src/?.lua;test/?.lua;runner/?.lua;${LUA_PATH:-};" lua bin/runner --suite=ljs {{ ARGS }}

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
