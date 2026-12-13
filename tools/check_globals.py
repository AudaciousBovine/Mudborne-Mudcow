"""Finds stray globals in a mod: names a mod reads or writes as globals
that the game's mod sandbox doesn't give it.

Mods share one global environment, so everything a mod makes should be
local. A typo, or a local used above the line that declares it, quietly
becomes a global (nil when read). This compiles each mod with LuaJIT (via
lupa) and lists every global read (GGET) or write (GSET) of a name that
isn't in the sandbox.

    python tools/check_globals.py src/MudcowCore/mod.lua [more files]

Exits 1 if anything is found. tests/run_tests.py runs it on every mod.
"""
import sys

from lupa import luajit21

# what the mod sandbox gives a mod (see tests/run.lua)
SANDBOX = set('pairs ipairs tostring tonumber type pcall error select unpack next setmetatable '
              'getmetatable rawget rawset string math table tn game love mod print assert'.split())

SCAN = r'''
function(src, name)
  local jutil = require('jit.util')
  -- the opcodes for reading / writing a global, found from tiny samples
  local function opOf(code)
    local fn = loadstring(code)
    local pc = 1
    while true do
      local ins = jutil.funcbc(fn, pc)
      if not ins then return nil end
      local ok, k = pcall(jutil.funck, fn, -bit.rshift(ins, 16) - 1)
      if ok and k == '__probe' then return bit.band(ins, 0xff) end
      pc = pc + 1
    end
  end
  local GGET, GSET = opOf('return __probe'), opOf('__probe = 1')
  local f, err = loadstring(src, name)
  if not f then return 'SYNTAX ' .. tostring(err) end
  local out, seen = {}, {}
  local function walk(fn)
    if seen[fn] then return end
    seen[fn] = true
    local pc = 1
    while true do
      local ins = jutil.funcbc(fn, pc)
      if not ins then break end
      local op = bit.band(ins, 0xff)
      if op == GGET or op == GSET then
        local k = jutil.funck(fn, -bit.rshift(ins, 16) - 1)
        table.insert(out, (op == GGET and 'read ' or 'write ') .. tostring(k) .. ' line ' .. tostring(jutil.funcinfo(fn, pc).currentline))
      end
      pc = pc + 1
    end
    local i = -1
    while true do
      local k = jutil.funck(fn, i)
      if k == nil then break end
      if type(k) == 'proto' then walk(k) end
      i = i - 1
    end
  end
  walk(f)
  return table.concat(out, '\n')
end'''


def check(path):
    """returns the stray globals in a mod file, one 'read x line n' per item"""
    lua = luajit21.LuaRuntime()
    with open(path, encoding='utf-8') as f:
        found = lua.eval(SCAN)(f.read(), path)
    if found.startswith('SYNTAX'):
        return [found]
    return [l for l in found.split('\n') if l and l.split()[1] not in SANDBOX]


def main():
    bad = False
    for path in sys.argv[1:]:
        stray = check(path)
        for line in stray:
            print(f'{path}: stray global: {line}')
        bad = bad or bool(stray)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
