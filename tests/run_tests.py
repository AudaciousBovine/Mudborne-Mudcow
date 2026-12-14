"""Runs the Mudcow mods against a fake Mudborne environment.

Needs Python 3 and lupa (pip install lupa), which bundles LuaJIT,
the same Lua the game runs on.

    python tests/run_tests.py
"""
import json
import os
import sys

from lupa import luajit21

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))
import check_globals  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
MODS = os.path.join(os.path.dirname(HERE), "src").replace("\\", "/")


def run(*files):
    lua = luajit21.LuaRuntime()
    lua.globals().MODS = MODS

    # real file reads + JSON for the shop presets
    def py_read(mod_id, name):
        path = os.path.join(MODS, str(mod_id).replace("mods/", ""), str(name))
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8") as f:
            return f.read()

    def to_lua(v):
        if isinstance(v, dict):
            return lua.table_from({k: to_lua(x) for k, x in v.items()})
        if isinstance(v, list):
            return lua.table_from([to_lua(x) for x in v])
        return v

    def py_json(text):
        return to_lua(json.loads(text))

    lua.globals().PYREAD = py_read
    lua.globals().PYJSON = py_json
    for name in files:
        with open(os.path.join(HERE, name), encoding="utf-8") as f:
            lua.execute(f.read())


def main():
    # syntax check every mod first
    lua = luajit21.LuaRuntime()
    check = lua.eval('function(s, n) local f, e = loadstring(s, n); return e or "ok" end')
    failed = False
    for mod in sorted(os.listdir(MODS)):
        path = os.path.join(MODS, mod, "mod.lua")
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                result = check(f.read(), mod)
            print(f"syntax {mod}: {result}")
            failed = failed or result != "ok"
            # names used as globals that the sandbox doesn't give a mod
            for line in check_globals.check(path):
                print(f"stray global in {mod}: {line}")
                failed = True
    if failed:
        sys.exit(1)
    run("stubs.lua", "run.lua", "test.lua")
    run("stubs.lua", "run.lua", "test_settings.lua")
    run("stubs.lua", "run.lua", "test_shops.lua")
    run("stubs.lua", "run.lua", "test_inventory.lua")
    run("stubs.lua", "run.lua", "test_glyphs.lua")
    run("stubs.lua", "run.lua", "test_interact.lua")
    run("stubs.lua", "run.lua", "test_actions.lua")
    print("all tests passed")


if __name__ == "__main__":
    main()
