-- shop tabs + Craft / Buy / Sell: Core's vanilla files, and other mods' changes
local G = game.g
local H = _H
USE_PYREAD = true
tn.internals.json.decode = function(s) return PYJSON(s) end
game.event.key = function() end
game.event.mouse = function() end
game.world.saveSettings = function() end
G.input = setmetatable({ config = { UP = { 'w', '' } }, mode = 1 }, tn.class.input)
G.audio = { call = function() end }
G.controller = { props = {} }
G.game_state = 'GAME'; G.world = 'awake'
tn.highlighted = {}
tn.draw.alpha = function() end

-- every item the shop files mention exists, a few with details
setmetatable(G.dictionary, { __index = function(t, k) return { oid = k } end })
G.dictionary.hammer1 = { oid = 'hammer1', category = 'tools', durability = 300, singular = true, recipe = { 0, { 'critter4', 1 }, { '', 0 }, { '', 0 } } }
G.dictionary.hammer_prop = { oid = 'hammer_prop', category = 'tools', durability = 300, singular = true }
G.dictionary.bucket1 = { oid = 'bucket1', recipe = { 5, { 'log', 1 }, { 'waterproof', 1 }, { '', 0 } } }
G.dictionary.mag = { oid = 'mag', progress = 'mag_unlock' }

-- the engine bits the shop menu uses
local Ui = {}; Ui.__index = Ui
function Ui:reposition(x, y) self.ox, self.oy = x, y end
function Ui:getMenu() return self.menu end
function Ui:drawself() end
function Ui:call(n, ...) if self.scripts[n] then return self.scripts[n](self, ...) end end
local function ui(menu, x, y, typ)
  local u = setmetatable({ ox = x, oy = y, type = typ, scripts = {}, props = {}, visible = true, id = tostring({}), menu = menu }, Ui)
  table.insert(menu.ui, u); return u
end
tn.class.ui = { new = function(self, x, y, spr, menu, typ) return ui(menu, x, y, typ) end }

-- the player's inventory
local slots = {}
local Slot = {}; Slot.__index = Slot
function Slot:call(n, a)
  if n == 'clear' then self.props.item = ''; self.props.count = 0 end
  if n == 'decr' then self.props.count = self.props.count - a; if self.props.count <= 0 then self.props.item = ''; self.props.count = 0 end end
end
local function give(item, count) table.insert(slots, setmetatable({ props = { item = item, count = count, pet = false, stats = {} } }, Slot)) end
G.player = H.mkobj('player', 0, 0)
G.player.menu = { inst = G.player, slots = slots }
tn.util.withMenus = function(fn) fn(G.player.menu) end
local made = {}
game.class.item = { new = function(self, x, y, item, count, stats) table.insert(made, { item = item, count = count, stats = stats }) end }

-- Hopert, made the way the game makes him (before mods load)
local function makeNpc(oid)
  local inst = H.mkobj(oid, 0, 0)
  inst.props.unlocks = {}
  inst.alarm = function() end
  inst.props.stock_ui = {}
  local m = { w = 198, h = 161, ui = {}, props = {}, scripts = {}, inst = inst }
  function m:resize(w, h) self.w, self.h = w, h end
  inst.menu = m
  ui(m, -13, 0, 'close')
  for s = 1, 24 do
    local u = ui(m, 8 + ((s - 1) % 6) * 19, 78 + math.floor((s - 1) / 6) * 19, 'shop')
    u.scripts.click = function() inst.vanilla_clicked = true end
    table.insert(inst.props.stock_ui, u)
  end
  m.props.output = ui(m, 150, 27, 'output'); m.props.output.props = { item = '', count = 0 }
  m.props.recipes = {}
  for i = 1, 3 do local r = ui(m, 127 + (i - 1) * 23, 55, 'recipe'); r.props = { item = '', count = 0 }; m.props.recipes[i] = r end
  m.props.trade = ui(m, 126, 138, 'trade'); m.props.trade.props = { valid = false }
  m.props.trade.scripts.click = function() inst.vanilla_traded = true end
  m.scripts.draw = function(menu, mx, my, bg) inst.drawn_at = mx end
  inst.scripts.stock = function(self) self.vanilla_stocked = true end
  -- like checkCrafting: enough of every ingredient lights up Trade
  inst.scripts.change = function(self)
    local have = {}
    for _, sl in ipairs(slots) do if sl.props.item ~= '' then have[sl.props.item] = (have[sl.props.item] or 0) + math.max(sl.props.count, 1) end end
    local ok = 0
    for _, r in ipairs(m.props.recipes) do if (have[r.props.item] or 0) >= r.props.count then ok = ok + 1 end end
    m.props.trade.props.valid = ok >= 3
  end
  G[oid] = inst
  return inst
end
local hop = makeNpc('npc1')
local rib = makeNpc('npc2')

local Q = loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
Q.step(0.01)
local m = hop.menu
local function stockItems(inst)
  local out = {}
  for _, u in ipairs(inst.props.stock_ui) do if u.props.item ~= '' then table.insert(out, u.props.item) end end
  return table.concat(out, ',')
end
local function find(typ, i)
  local n = 0
  for _, u in ipairs(m.ui) do if u.type == typ then n = n + 1; if n == i then return u end end end
end

-- vanilla: widened, tabs on the left, Tools first
assert(m.w == 220, 'menu not widened')
assert(hop.props.stock_ui[1].ox == 30 and m.props.trade.ox == 148, 'content not shifted right')
assert(find('close', 1).ox == -13, 'close button moved')
m.scripts.draw(m, 100, 0, true); assert(hop.drawn_at == 122, 'game drawing not shifted')
-- no mod has turned Buy on, so the Buy items sit under Craft and there are no mode buttons
assert(stockItems(hop) == 'net1,mag,axe1,hammer1,bucket1', 'tools tab: ' .. stockItems(hop))
for i = 1, 3 do assert(not find('mb_shopmode', i).visible, 'mode button ' .. i .. ' shown') end
assert(find('mb_shoptab', 1).visible and find('mb_shoptab', 2).visible and find('mb_shoptab', 3).visible, 'tabs')
-- mag is locked (progress key), net1 is picked first and is free
assert(m.props.output.props.item == 'net1' and m.props.recipes[1].props.item == '', 'first item not selected')
-- the bucket, with the file's price and count
hop.props.stock_ui[5].scripts.click(hop.props.stock_ui[5])
assert(m.props.output.props.item == 'bucket1' and m.props.output.props.count == 5 and m.props.recipes[2].props.item == 'waterproof', 'bucket price')
-- a locked item can't be picked
hop.props.stock_ui[4].scripts.click(hop.props.stock_ui[4])
hop.props.stock_ui[2].scripts.click(hop.props.stock_ui[2])
assert(m.props.output.props.item == 'hammer1', 'locked item was picked')
hop.props.unlocks.mag_unlock = true
hop.props.stock_ui[2].scripts.click(hop.props.stock_ui[2])
assert(m.props.output.props.item == 'mag', 'unlocked item not picked')
-- Machines tab
find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2))
assert(hop.props.stock_ui[1].props.item == 'composter', 'machines tab: ' .. stockItems(hop))
assert(find('mb_shoptab', 2).scripts.tooltip().title == 'Machines')
-- the bench isn't sold while the setting is off (the default)
assert(not stockItems(hop):find('mudcow_craftingbench'), 'bench sold with the setting off')
-- dream world swaps the world-only items
G.world = 'dream'; find('mb_shoptab', 3).scripts.click(find('mb_shoptab', 3))
assert(stockItems(hop):find('zen12') and not stockItems(hop):find('zen11'), 'world filter: ' .. stockItems(hop))
G.world = 'awake'
-- trading through ours: the critter is taken, the item given with full durability
find('mb_shoptab', 1).scripts.click(find('mb_shoptab', 1))
hop.props.stock_ui[4].scripts.click(hop.props.stock_ui[4])  -- hammer1
give('critter4', 2)
hop:call('change')
assert(m.props.trade.props.valid, 'trade not valid')
m.props.trade.scripts.click(m.props.trade)
assert(made[#made].item == 'hammer1' and made[#made].stats.mhp == 300 and slots[1].props.count == 1, 'trade failed')
assert(not hop.vanilla_traded and not hop.vanilla_stocked, 'vanilla shop code ran')
print('shop vanilla ok')

-- a mod (registered after Core loaded) turns Buy on and adds a Craft recipe
G.mudcow.shops.TestMod = function(shop)
  shop.enable('buy')
  shop.add('hopert', 'tool', { item = 'hammer_prop', craft = { { 'hammer1', 1 }, { 'log', 5 } } })
  shop.add('craftingbench', 'tool', { item = 'hammer_prop', craft = { { 'hammer1', 1 }, { 'log', 5 } } })
  shop.remove('hopert', 'axe1')
  shop.set('hopert', 'net1', { craft = { { 'log', 1 }, { 'reeds', 5 } } })
end
Q.step(0.01)
assert(find('mb_shopmode', 1).visible and find('mb_shopmode', 1).props.mode == 'buy', 'buy at the bottom')
assert(find('mb_shopmode', 2).props.mode == 'craft' and not find('mb_shopmode', 3).visible, 'craft above buy')
find('mb_shopmode', 1).scripts.click(find('mb_shopmode', 1))
assert(stockItems(hop) == 'net1,mag,hammer1', 'buy tools (axe removed): ' .. stockItems(hop))
assert(find('mb_shoptab', 1).visible and not find('mb_shoptab', 2).visible, 'buy only has tools')
find('mb_shopmode', 2).scripts.click(find('mb_shopmode', 2))
-- net1 now has a Craft price too, so it shows in both
assert(stockItems(hop) == 'net1,bucket1,hammer_prop', 'craft tools: ' .. stockItems(hop))
hop.props.stock_ui[3].scripts.click(hop.props.stock_ui[3])
assert(m.props.recipes[1].props.item == 'hammer1' and m.props.recipes[2].props.item == 'log' and m.props.recipes[2].props.count == 5)
give('hammer1', 0); give('log', 5)
hop:call('change')
m.props.trade.scripts.click(m.props.trade)
assert(made[#made].item == 'hammer_prop' and made[#made].count == 0, 'craft failed')
for _, sl in ipairs(slots) do assert(sl.props.item ~= 'hammer1' and sl.props.item ~= 'log', 'ingredients not taken: ' .. sl.props.item) end
-- the bench has something now, but Hopert only sells it with Core's setting on (off by default)
find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2))
assert(not stockItems(hop):find('mudcow_craftingbench'), 'bench sold with the setting off: ' .. stockItems(hop))
-- with the setting on it is sold even when nothing can be made on it yet
do
  local cs = G.mudcow.settings.MudcowCore
  local saved_reg = G.mudcow.shops.TestMod
  G.mudcow.shops.TestMod = nil
  cs.cfg.sell_craftingbench = true; cs.changed('sell_craftingbench')
  find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2))
  local modes = find('mb_shopmode', 2)
  if modes and modes.visible and modes.props.mode == 'craft' then modes.scripts.click(modes) find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2)) end
  assert(stockItems(hop):find('mudcow_craftingbench'), 'empty bench not sold with the setting on: ' .. stockItems(hop))
  cs.cfg.sell_craftingbench = false
  G.mudcow.shops.TestMod = saved_reg; cs.changed('sell_craftingbench')
end
local core_set = G.mudcow.settings.MudcowCore
assert(core_set and core_set.cfg.sell_craftingbench == false, 'Core sell_craftingbench setting missing or not off')
core_set.cfg.sell_craftingbench = true; core_set.changed('sell_craftingbench')
find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2))
assert(stockItems(hop):find('mudcow_craftingbench'), 'bench not sold: ' .. stockItems(hop))
core_set.cfg.sell_craftingbench = false; core_set.changed('sell_craftingbench')
find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2))
assert(not stockItems(hop):find('mudcow_craftingbench'), 'bench still sold after the setting went off')
print('shop mod api ok')

-- your own file replaces the starting one, and can turn Sell on itself
H.store['mudcow_shop_hopert.json'] = { modes = { 'sell' }, tabs = {
  { id = 'furniture', icon = 'crate1', items = {
    { item = 'crate1', buy = { { 'log', 2 } }, sell = { take = 1, give = { 'log', 3 } } },
    { item = 'missing_mod_item', buy = { { 'log', 1 } } },
  } } } }
G.mudcow.shops.TestMod = nil
setmetatable(G.dictionary, nil)
G.dictionary.crate1 = { oid = 'crate1' }; G.dictionary.log = { oid = 'log' }
Q.step(0.01)
assert(stockItems(hop) == 'crate1', 'unknown item not skipped: ' .. stockItems(hop))
assert(find('mb_shopmode', 1).props.mode == 'sell' and find('mb_shopmode', 2).props.mode == 'craft', 'sell under craft')
find('mb_shopmode', 1).scripts.click(find('mb_shopmode', 1))
assert(m.props.output.props.item == 'log' and m.props.output.props.count == 3 and m.props.recipes[1].props.item == 'crate1', 'sell recipe')
give('crate1', 1)
hop:call('change')
m.props.trade.scripts.click(m.props.trade)
assert(made[#made].item == 'log' and made[#made].count == 3, 'sell failed')
print('shop sell ok')

-- the crafting bench: placed, stocked by mods, crafts, and is kept in mods/data
H.store['mudcow_shop_hopert.json'] = nil
setmetatable(G.dictionary, { __index = function(t, k) return { oid = k } end })
G.dictionary.hammer_prop = { oid = 'hammer_prop', durability = 300, singular = true }
G.mudcow.shops.TestMod = function(shop)
  shop.add('craftingbench', 'tool', { item = 'hammer_prop', craft = { { 'hammer1', 1 }, { 'log', 5 } } })
end
Q.step(0.01)
assert(G.dictionary.mudcow_craftingbench and G.dictionary.mudcow_craftingbench.placeable == 'mudcow_craftingbench', 'bench not defined')
local function ext(o) function o:extend(cls) for k, v in pairs(cls) do if k ~= 'new' then self.scripts[k] = v end end end end
game.class.mobj = { new = function(self, x, y, def, layer)
  local o = H.mkobj(def.oid, x, y); o.layer = layer; ext(o)
  o.alarm = function() end
  local bm = { w = def.menu.w, h = def.menu.h, ui = {}, props = {}, scripts = {}, inst = o }
  function bm:resize(w, h) self.w, self.h = w, h end
  o.menu = bm
  ui(bm, -13, 0, 'close')
  return o end }
local function propsUi(menu, x, y, typ, p) local u = ui(menu, x, y, typ); u.props = p; return u end
game.class.ui_shop = { new = function(self, x, y, menu) return propsUi(menu, x, y, 'shop', { item = '' }) end }
game.class.ui_recipe = { new = function(self, x, y, menu, typ) return propsUi(menu, x, y, typ, { item = '', count = 0 }) end }
game.class.ui_button = { new = function(self, x, y, spr, menu, typ) return propsUi(menu, x, y, typ, {}) end }
G.settings = { file = 2 }
local bench = game.class.mudcow_craftingbench:new(32, 48, G.dictionary.mudcow_craftingbench, 0)
bench.props.awake_only = true
assert(bench.menu.w == 220 and bench.menu.label == 'CRAFTING BENCH', 'bench menu')
assert(stockItems(bench):find('hammer_prop'), 'bench stock: ' .. stockItems(bench))
assert(bench.menu.props.recipes[1].props.item == 'hammer1', 'bench recipe')
give('hammer1', 0); give('log', 5)
bench:call('change')
assert(bench.menu.props.trade.props.valid, 'bench trade not valid')
local n0 = #made
bench.menu.props.trade.scripts.click(bench.menu.props.trade)
assert(#made == n0 + 1 and made[#made].item == 'hammer_prop', 'bench craft failed')
assert(bench.scripts.save() == nil, 'bench would go into the game save')
Q.save()
local saved = H.store['mudcow_craftingbenches_slot2.json'].crafting_benches
assert(#saved == 1 and saved[1].x == 32 and saved[1].a == true, 'bench not kept')
Q.start()
local back = nil
for _, o in pairs(tn.internals.objs) do if o.oid == 'mudcow_craftingbench' and not o.destroyed and o ~= bench then back = o end end
assert(back and back.x == 32 and back.props.awake_only, 'bench not restored')
print('bench ok')

-- Core v1.0 called it 'bench': the old vendor name, placed-bench file, item id
-- and setting all still work, and turn into the Crafting Bench ones
assert(G.dictionary.mudcow_bench and G.dictionary.mudcow_bench.placeable == 'mudcow_craftingbench', 'v1.0 item id not kept')
G.mudcow.shops.TestOld = function(shop)
  shop.add('bench', 'tool', { item = 'oldname_item', craft = { { 'log', 1 } } })
end
Q.step(0.01)
assert(stockItems(back):find('oldname_item'), "'bench' vendor name not taken: " .. stockItems(back))
G.mudcow.shops.TestOld = nil
H.store['mudcow_craftingbenches_slot2.json'] = nil
H.store['mudcow_benches_slot2.json'] = { benches = { { x = 64, y = 16, l = 0 } } }
Q.start()
local from_old = nil
for _, o in pairs(tn.internals.objs) do if o.oid == 'mudcow_craftingbench' and not o.destroyed and o.x == 64 then from_old = o end end
assert(from_old, 'v1.0 placed bench file not read')
local old_slot = { props = { item = 'mudcow_bench', count = 2, stats = {} } }
function old_slot:call(f, item, count) if f == 'set' then self.props.item, self.props.count = item, count end end
local owm = tn.util.withMenus
tn.util.withMenus = function(fn) fn({ slots = { old_slot } }) end
Q.step(0.01)
tn.util.withMenus = owm
assert(old_slot.props.item == 'mudcow_craftingbench' and old_slot.props.count == 2, 'v1.0 bench item not renamed')
H.store['mudcow_settings_MudcowCore.json'] = { sell_bench = true }
loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
assert(G.mudcow.settings.MudcowCore.cfg.sell_craftingbench == true, 'v1.0 sell_bench setting not carried over')
print('crafting bench v1.0 names ok')
