-- shop tabs + Buy / Craft / Sell from the JSON presets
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

-- every item the presets mention exists, a few with details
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

local Q = loadMod(MODS .. '/MudcowQoL/mod.lua', 'mods/MudcowQoL')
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

-- vanilla sorted: widened, tabs on the left, Tools first
assert(m.w == 220, 'menu not widened')
assert(hop.props.stock_ui[1].ox == 30 and m.props.trade.ox == 148, 'content not shifted right')
assert(find('close', 1).ox == -13, 'close button moved')
m.scripts.draw(m, 100, 0, true); assert(hop.drawn_at == 122, 'game drawing not shifted')
assert(stockItems(hop) == 'net1,mag,axe1,hammer1', 'tools tab (buy): ' .. stockItems(hop))
-- mag is locked (progress key), net1 is picked first and is free
assert(m.props.output.props.item == 'net1' and m.props.recipes[1].props.item == '', 'first item not selected')
-- in Buy only Tools has anything (the rest costs materials), so only that tab shows
assert(find('mb_shoptab', 1).visible and not find('mb_shoptab', 2).visible and not find('mb_shoptab', 3).visible, 'buy tabs')
-- bugs/frogs alone are Buy, materials are Craft: Hopert has both
assert(find('mb_shopmode', 1).props.mode == 'buy' and find('mb_shopmode', 2).props.mode == 'craft', 'buy + craft buttons')
-- the bucket is made from materials, so it's under Craft, with the file's price and count
find('mb_shopmode', 2).scripts.click(find('mb_shopmode', 2))
assert(stockItems(hop) == 'bucket1', 'tools tab (craft): ' .. stockItems(hop))
assert(m.props.output.props.item == 'bucket1' and m.props.output.props.count == 5 and m.props.recipes[2].props.item == 'waterproof', 'bucket price')
find('mb_shopmode', 1).scripts.click(find('mb_shopmode', 1))
hop.props.stock_ui[4].scripts.click(hop.props.stock_ui[4])
-- a locked item can't be picked
hop.props.stock_ui[2].scripts.click(hop.props.stock_ui[2])
assert(m.props.output.props.item == 'hammer1', 'locked item was picked')
hop.props.unlocks.mag_unlock = true
hop.props.stock_ui[2].scripts.click(hop.props.stock_ui[2])
assert(m.props.output.props.item == 'mag', 'unlocked item not picked')
-- Machines tab (Craft)
find('mb_shopmode', 2).scripts.click(find('mb_shopmode', 2))
assert(find('mb_shoptab', 2).visible and find('mb_shoptab', 3).visible, 'craft tabs')
find('mb_shoptab', 2).scripts.click(find('mb_shoptab', 2))
assert(hop.props.stock_ui[1].props.item == 'composter', 'machines tab: ' .. stockItems(hop))
assert(find('mb_shoptab', 2).scripts.tooltip().title == 'Machines')
-- dream world swaps the world-only items
G.world = 'dream'; find('mb_shoptab', 3).scripts.click(find('mb_shoptab', 3))
assert(stockItems(hop):find('zen12') and not stockItems(hop):find('zen11'), 'world filter: ' .. stockItems(hop))
G.world = 'awake'
find('mb_shopmode', 1).scripts.click(find('mb_shopmode', 1))
-- buying through our trade: the critter is taken, the item given with full durability
find('mb_shoptab', 1).scripts.click(find('mb_shoptab', 1))
hop.props.stock_ui[4].scripts.click(hop.props.stock_ui[4])  -- hammer1
give('critter4', 2)
hop:call('change')
assert(m.props.trade.props.valid, 'trade not valid')
m.props.trade.scripts.click(m.props.trade)
assert(made[#made].item == 'hammer1' and made[#made].stats.mhp == 300 and slots[1].props.count == 1, 'buy failed')
print('shop buy ok')

-- Mudcow preset: Craft the Renovator's Hammer from a hammer + logs
local reg = G.mudcow.settings.MudcowQoL
reg.cfg.preset_vanilla_sorted = false; reg.cfg.preset_mudcow = true
reg.changed('preset_mudcow')
assert(find('mb_shopmode', 1).visible and find('mb_shopmode', 1).props.mode == 'buy', 'buy at the bottom')
assert(find('mb_shopmode', 2).props.mode == 'craft' and not find('mb_shopmode', 3).visible, 'craft above buy')
find('mb_shopmode', 2).scripts.click(find('mb_shopmode', 2))
assert(stockItems(hop) == 'bucket1,hammer_prop', 'craft tab: ' .. stockItems(hop))
hop.props.stock_ui[2].scripts.click(hop.props.stock_ui[2])
assert(m.props.recipes[1].props.item == 'hammer1' and m.props.recipes[2].props.item == 'log' and m.props.recipes[2].props.count == 5)
give('hammer1', 0); give('log', 5)
hop:call('change')
m.props.trade.scripts.click(m.props.trade)
assert(made[#made].item == 'hammer_prop' and made[#made].count == 0, 'craft failed')
for _, sl in ipairs(slots) do assert(sl.props.item ~= 'hammer1' and sl.props.item ~= 'log', 'ingredients not taken: ' .. sl.props.item) end
-- Ribbert has no craft recipe for an item we don't know? (shovel_prop is known here)
assert(not hop.vanilla_traded and not hop.vanilla_stocked, 'vanilla shop code ran')
print('shop craft ok')

-- your own file wins over the preset: a Sell trade
H.store['mudcow_shop_hopert.json'] = { modes = { 'buy', 'sell' }, tabs = {
  { id = 'furniture', icon = 'crate1', items = {
    { item = 'crate1', buy = { { 'log', 2 } }, sell = { take = 1, give = { 'log', 3 } } },
    { item = 'missing_mod_item', buy = { { 'log', 1 } } },
  } } } }
setmetatable(G.dictionary, nil)
G.dictionary.crate1 = { oid = 'crate1' }; G.dictionary.log = { oid = 'log' }
reg.changed('preset_mudcow')
assert(stockItems(hop) == 'crate1', 'unknown item not skipped: ' .. stockItems(hop))
assert(find('mb_shopmode', 1).props.mode == 'sell' and find('mb_shopmode', 2).props.mode == 'buy', 'order: sell, buy, craft from the bottom')
find('mb_shopmode', 1).scripts.click(find('mb_shopmode', 1))
assert(m.props.output.props.item == 'log' and m.props.output.props.count == 3 and m.props.recipes[1].props.item == 'crate1', 'sell recipe')
give('crate1', 1)
hop:call('change')
m.props.trade.scripts.click(m.props.trade)
assert(made[#made].item == 'log' and made[#made].count == 3, 'sell failed')
print('shop sell ok')

-- the crafting bench: placed, stocked from bench.json, crafts, and is kept in mods/data
H.store['mudcow_shop_hopert.json'] = nil
setmetatable(G.dictionary, { __index = function(t, k) return { oid = k } end })
G.dictionary.hammer_prop = { oid = 'hammer_prop', durability = 300, singular = true }
reg.changed('preset_mudcow')
assert(G.dictionary.mudcow_bench and G.dictionary.mudcow_bench.placeable == 'mudcow_bench', 'bench not defined')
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
local bench = game.class.mudcow_bench:new(32, 48, G.dictionary.mudcow_bench, 0)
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
local saved = H.store['mudcow_benches_slot2.json'].benches
assert(#saved == 1 and saved[1].x == 32 and saved[1].a == true, 'bench not kept')
Q.start()
local back = nil
for _, o in pairs(tn.internals.objs) do if o.oid == 'mudcow_bench' and not o.destroyed and o ~= bench then back = o end end
assert(back and back.x == 32 and back.props.awake_only, 'bench not restored')
print('bench ok')
