.PHONY: test lint rock pack install uninstall test262 examples

test:
	@LUA_PATH="src/?.lua;;" busted --output=gtest test/

lint:
	@lua-language-server --check . 2>&1

rock:
	@luarocks make --local rockspec/ljs-0.6.1-1.rockspec

pack:
	@luarocks pack rockspec/ljs-0.6.1-1.rockspec

install: rock

uninstall:
	@luarocks remove ljs

test262:
	@LUA_PATH="src/?.lua;test/?.lua;;" busted --output=gtest --helper=test/test262_helper.lua --pattern=never $(ARGS)

examples:
	@LUA_PATH="src/?.lua;;" lua scripts/gen_examples.lua
