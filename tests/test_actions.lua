-- ACT: the action table and its binds file (step 1 of the controls rewrite)
local G = game.g
game.world.resetGame = function() end; game.world.saveSettings = function() end
game.ui.getTooltip = function() end
game.gamepad = { findJoysticks = function() end }
game.event.gamepad = function() end
game.world.pauseGame = function() end
G.input = setmetatable({ config = { INVENTORY = { 'b', 'start' }, TARGET = { 'q', '' }, SHIFT = { 'lshift', 'leftshoulder' },
  ESCAPE = { 'escape', 'b' } }, mode = 1 }, tn.class.input)
G.audio = { call = function() end }
G.mods = {}
G.mouse = { x = 0, y = 0, props = {}, call = function() end }
local store = _H.store
-- old files are not read (reset to the new defaults)
store['dual_binds.json'] = { BACK_MAIN = 'x' }
local Q = loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
local A = Q.act

-- defaults from her plan
local function keys(id) local k1, k2 = A.keys(id) return k1 .. ',' .. k2 end
assert(keys('back') == 'q,' and A.pad('back') == 'b', 'Menu Back defaults')
assert(keys('tongue') == 'f,mouse2' and A.pad('tongue') == 'x', 'Tongue defaults')
assert(keys('quickstack') == 'q,mouse3' and A.pad('quickstack') == 'y', 'Quickstack defaults')
assert(keys('inventory') == 'b,' and A.pad('inventory') == 'start', 'Inventory defaults')
assert(A.pad('focusbooks') == 'triggerright' and A.BY.focusbooks.hold, 'Focus Book Bar')
assert(A.BY.back.sub == 'menu' and A.BY.pause.sub == 'menu', 'menu subtab')
assert(keys('hotbarl') == 'wheel,' and keys('hotbarr') == 'wheel,', 'wheel')
assert(keys('slot10') == '0,' and A.BY.slot10.locked, 'hotbar slot 10')
for _, t in ipairs(A.LIST) do
  assert(t.group == 'menu' or t.group == 'gameplay' or t.group == 'interface', 'bad group ' .. t.id)
  assert(t.label and t.sub, 'no label / subtab ' .. t.id)
end

-- priority: menu, gameplay, interface; interface before gameplay when hovered
local function ids(l) local o = {} for _, t in ipairs(l) do table.insert(o, t.id) end return table.concat(o, ',') end
assert(ids(A.boundTo('key', 'q')) == 'back,quickstack', 'q: ' .. ids(A.boundTo('key', 'q')))
assert(ids(A.boundTo('key', 'mouse3')) == 'quickstack,sort,useitem', 'mouse3 not hovered')
assert(ids(A.boundTo('key', 'mouse3', true)) == 'sort,useitem,quickstack', 'mouse3 hovered')
assert(ids(A.boundTo('pad', 'x')) == 'proceed,tongue,pickhalf,clearpick', 'pad x: ' .. ids(A.boundTo('pad', 'x')))
assert(#A.boundTo('key', '') == 0, 'empty token matched')

-- binds: only changes are stored, locked can't change
assert(A.setKey('select', 1, 'x') == false and keys('select') == 'mouse1,', 'locked changed')
assert(A.setKey('back', 2, 'backspace'))
assert(keys('back') == 'q,backspace', 'second bind')
assert(store['mudcow_binds.json'].back.key2 == 'backspace' and store['mudcow_binds.json'].back.key1 == nil, 'stored more than the change')
assert(A.setKey('back', 1, '') and keys('back') == ',backspace', 'unbind')
assert(A.setPad('hop', 'a') and A.pad('hop') == 'a', 'pad bind')
assert(ids(A.boundTo('pad', 'a')) == 'select,interact,hop,pickup', 'pad a: ' .. ids(A.boundTo('pad', 'a')))
A.setPad('hop', nil)
assert(A.pad('hop') == 'b' and store['mudcow_binds.json'].hop == nil, 'pad default not tidied')
A.setKey('back', 1, nil); A.setKey('back', 2, nil)
assert(store['mudcow_binds.json'].back == nil, 'default not tidied')

-- load: unknown / locked / junk ignored
store['mudcow_binds.json'] = { tongue = { key1 = 'g' }, select = { key1 = 'x' }, nope = { pad = 'a' }, hop = { pad = 5 } }
A.load()
assert(keys('tongue') == 'g,mouse2', 'load')
assert(keys('select') == 'mouse1,' and A.binds.nope == nil and A.binds.hop == nil, 'load kept junk')
A.reset('tongue')
assert(keys('tongue') == 'f,mouse2', 'reset one')
A.setKey('ribbit', 1, 'k'); A.reset()
assert(keys('ribbit') == 'r,' and next(A.binds) == nil, 'reset all')
print('test_actions ok')
