-- the game's own glyphs drawn as hers (Core's GLYPH), following the binds
local G = game.g
game.event.key = function(k) end
game.event.mouse = function() end
game.world.resetGame = function() end; game.world.saveSettings = function() end
game.ui.getTooltip = function() end
game.gamepad = { findJoysticks = function() end }
game.event.gamepad = function() end
game.world.pauseGame = function() end
G.input = setmetatable({ config = { INVENTORY = { 'e', 'start' }, TARGET = { 'q', '' }, SHIFT = { 'lshift', 'leftshoulder' } }, mode = 1 }, tn.class.input)
G.audio = { call = function() end }
G.mods = {}
-- the game's own sprites (its sizes)
tn.class.texture:new('game', 'game')
tn.class.sprite:new('sp_key_e', 'game', 0, 0, 9, 13, 1)
tn.class.sprite:new('sp_key_shift', 'game', 0, 0, 29, 15, 1)
tn.class.sprite:new('sp_gp_start1', 'game', 0, 0, 11, 11, 1)
tn.class.sprite:new('sp_gp_dpup_mini', 'game', 0, 0, 8, 10, 1)
-- the game's convertKeys: its own gamepad swaps
game.ui.convertKeys = function(text) return (text:gsub('<sp_key_e>', '<sp_gp_start1>')) end
local drawn = {}
tn.draw.sprite = function(id, f, x, y) table.insert(drawn, { id = id, x = x, y = y }) end
tn.draw.text = function(t, x, y) table.insert(drawn, { text = tostring(t), x = x, y = y }) end
local Q = loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
Q.step(0.01)
local function draws(fn) drawn = {}; fn(); return drawn end
local function has(list, id) for _, d in ipairs(list) do if d.id == id or d.text == id then return d end end end

-- the game's E keycap (its texts mean Inventory): her small keycap with
-- Inventory's key (B, her default), art where the game's was
local d = draws(function() tn.draw.sprite('sp_key_e', 1, 50, 20) end)
assert(has(d, 'sp_mudcow_key_s') and has(d, 'B'), 'sp_key_e not drawn as her keycap with B')
assert(not has(d, 'sp_key_e'), "the game's own E still drawn")
-- it follows the bind: Inventory on Tab is the medium keycap, and texts make room
G.input.config.INVENTORY = { 'tab', 'start' }
Q.step(0.01)
d = draws(function() tn.draw.sprite('sp_key_e', 1, 50, 20) end)
assert(has(d, 'sp_mudcow_key_m') and has(d, 'TAB'), 'Inventory rebind not shown')
assert(tn.internals.sprites['sp_key_e'].width == 27, 'text room not our keycap: ' .. tn.internals.sprites['sp_key_e'].width)
-- Shift (either side) is SHFT
G.input.config.SHIFT = { 'rshift', 'leftshoulder' }
d = draws(function() tn.draw.sprite('sp_key_shift', 1, 0, 0) end)
assert(has(d, 'SHFT'), 'shift tag not SHFT')
-- gamepad: the texts' tags become the job's bound button
local text = game.ui.convertKeys('open it with <sp_key_e> now')
assert(text == 'open it with <sp_key_mudcow_inventory> now', 'convertKeys: ' .. text)
G.gamepad_type = 1
Q.setPadBind('inventory', 'y')
d = draws(function() tn.draw.sprite('sp_key_mudcow_inventory', 1, 0, 0) end)
assert(has(d, 'sp_mudcow_gp_y1'), 'job tag not the bound button')
-- the game's own start button drawn directly: the Inventory job's button, centred
d = draws(function() tn.draw.sprite('sp_gp_start1', 1, 100, 100) end)
local y = has(d, 'sp_mudcow_gp_y1')
-- her 13 x 13 art (cell offset 2, 1) centred on the game's 11 x 11: art at 99, cell at 97, 98
assert(y and y.x == 97 and y.y == 98, 'not centred on the game spot: ' .. tostring(y and y.x) .. ',' .. tostring(y and y.y))
Q.setPadBind('inventory', nil)
-- books' mini d-pads: her mini for a d-pad bind
d = draws(function() tn.draw.sprite('sp_gp_dpup_mini', 1, 14, 21) end)
assert(has(d, 'sp_mudcow_gp_dpup_mini'), 'mini d-pad not hers')
-- Book 3 is d-pad right, Book 4 d-pad down (as the game opens them)
assert(Q.padBindOf('book3') == 'dpright' and Q.padBindOf('book4') == 'dpdown', 'books 3 / 4 swapped')
print('game glyphs ok')

-- the gamepad help list (the player's top-left HUD): its stick clicks mean
-- Trash (now R press) and Sort / Gather (now Y); elsewhere a turning stick
tn.class.sprite:new('sp_gp_lstick', 'game', 0, 0, 14, 14, 1)
tn.class.sprite:new('sp_gp_rstick', 'game', 0, 0, 14, 14, 1)
local Q2 = loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
G.player = { gui_tl = { scripts = { draw = function() tn.draw.sprite('sp_gp_lstick', 1, 3, 70); tn.draw.sprite('sp_gp_rstick', 1, 3, 85) end } } }
Q2.step(0.01)
d = draws(function() G.player.gui_tl.scripts.draw() end)
local ids = {} for _, x in ipairs(d) do table.insert(ids, tostring(x.id or x.text)) end
assert(has(d, 'sp_mudcow_gp_rpress') and not has(d, 'sp_mudcow_gp_lpress') and table.concat(ids, ','):find('_y'), 'help list sticks not the actions buttons: ' .. table.concat(ids, ','))
d = draws(function() tn.draw.sprite('sp_gp_rstick', 1, 0, 0) end)
assert(has(d, 'sp_mudcow_gp_rtilt'), 'mechanism stick not the turning stick')
print('help list ok')

-- Proceed (E / X) presses the open window's Proceed button; the button shows
-- its prompt inside on the left and stays on a gamepad
do
  local clicked = 0
  local trade = { id = 'trade', visible = true, props = { valid = true, label = 'ui_npc_trade' }, width = 68, height = 18,
    bbox = { l = 0, t = 0, r = 67, b = 17, w = 68, h = 18 }, scripts = { draw = function() end } }
  function trade:call(name, ...) if name == 'click' then clicked = clicked + 1 end end
  local shop = { is_open = true, ui = { trade } }
  local owm = tn.util.withMenus
  tn.util.withMenus = function(fn) fn(shop) end
  G.locale.ui_npc_trade = 'TRADE'
  G.colors = G.colors or {}
  -- mark it as Core marks a shop's Trade (through a real patch would need a
  -- vendor: the API other mods use is the same)
  G.mudcow = G.mudcow or {}
  local Q3 = loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
  Q3.markPrompt(trade, 'proceed')
  G.game_state = 'GAME'; G.paused = false; G.console = ''
  G.input.config.INVENTORY = { 'b', 'start' }
  G.input.config.ESCAPE = { 'escape', 'b' }
  game.event.key('e')
  assert(clicked == 1, 'E did not press the Proceed button')
  -- an invalid Trade isn't pressed, but E still does nothing else there
  trade.props.valid = false
  game.event.key('e')
  assert(clicked == 1, 'invalid Proceed button pressed')
  trade.props.valid = true
  -- the prompt: E's keycap inside on the left, the label after it
  d = draws(function() trade.scripts.draw(trade, 10, 10) end)
  local key = has(d, 'sp_mudcow_key_s')
  assert(key and has(d, 'E') and has(d, 'TRADE'), 'Proceed prompt not drawn')
  assert(has(d, 'TRADE').x > has(d, 'E').x, 'label not after the prompt')
  -- one pixel taller (hover box too); prompt + label centred together:
  -- E's art (11) + 4 + TRADE (5 x 6 in the stubs) = 45 on 68: starts at 10 + 11
  assert(trade.bbox.b == 18 and trade.bbox.h == 19, 'hover box not one pixel taller')
  local keycap = has(d, 'sp_mudcow_key_s')
  assert(keycap.x == 10 + 11 - 3, 'prompt not centred with its label: ' .. keycap.x)   -- art at 21, cell 3 left of it
  -- on a gamepad: the Proceed job's button (X)
  G.gamepad = true; G.gamepad_type = 1
  d = draws(function() trade.scripts.draw(trade, 10, 10) end)
  assert(has(d, 'sp_mudcow_gp_x1'), 'gamepad prompt not X')
  G.gamepad = false
  -- nothing to proceed: E is the game's again
  shop.is_open = false
  game.event.key('e')
  assert(clicked == 1, 'pressed with no window open')
  tn.util.withMenus = owm
end
assert(Q.padBindOf('proceed') == 'x', 'gamepad Proceed not X')
print('proceed ok')

-- her UI sheet: a piece whose hover is an outline draws "frame 2" as the
-- piece plus the outline (the game draws the mod cards' wrench that way)
d = draws(function() tn.draw.sprite('sp_mudcow_gear', 2, 5, 5) end)
assert(has(d, 'sp_mudcow_gear') and has(d, 'sp_mudcow_gear_hover'), 'wrench hover not the outline')
d = draws(function() tn.draw.sprite('sp_mudcow_gear', 1, 5, 5) end)
assert(has(d, 'sp_mudcow_gear') and not has(d, 'sp_mudcow_gear_hover'), 'wrench outline without hover')
print('ui sheet ok')

-- bind slots: the input centred in the slot (her call, 2026-12-15)
do
  local x, _, w = Q.glyphSlot('key', 'e', { w = 45, dry = true })
  assert(w == 13 and x == 55 + 16, 'small keycap not centred in its slot: ' .. x)
  x, _, w = Q.glyphSlot('key', 'e', { dry = true })
  assert(x == 100 - w, 'slot without a width not right-aligned')
  x = Q.glyphSlot('key', '', { w = 45, dry = true })
  assert(x == 55, 'empty slot not filling its place')
end
print('slot centring ok')
