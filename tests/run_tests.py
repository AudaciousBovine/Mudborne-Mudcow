"""Runs the Mudcow mods against a fake Mudborne environment.

Needs Python 3 and lupa (pip install lupa), which bundles LuaJIT,
the same Lua the game runs on.

    python tests/run_tests.py
"""
import os
import sys

from lupa import luajit21

HERE = os.path.dirname(os.path.abspath(__file__))
MODS = os.path.join(os.path.dirname(HERE), "src").replace("\\", "/")


def run(*files):
    lua = luajit21.LuaRuntime()
    lua.globals().MODS = MODS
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
    if failed:
        sys.exit(1)
    run("stubs.lua", "run.lua", "test.lua")
    run("stubs.lua", "run.lua", "test_settings.lua")
    print("all tests passed")


if __name__ == "__main__":
    main()
