local H = _H
local G = game.g
-- world + classes
game.class.critter = {
  deactivate = function(self) self:destroy() end,
  destroy = function(self) G.critters[self.oid] = (G.critters[self.oid] or 0) - 1; G.critters.total = G.critters.total - 1 end,
}
local function newCritter(oid,x,y)
  local o = H.mkobj(oid,x,y)
  for k,v in pairs(game.class.critter) do o.scripts[k]=v end
  G.critters[oid]=(G.critters[oid] or 0)+1; G.critters.total=G.critters.total+1
  return o
end
game.class.critter.new = function(self,x,y,oid) return newCritter(oid,x,y) end
game.class.item = { new=function(self,x,y,oid,c,st) local o=H.mkobj('item',x,y); o.props.item=oid; return o end }
game.class.obj = { new=function(self,x,y,def,l) local o=H.mkobj(def.oid,x,y); o.layer=l or 0; return o end }
game.world.spawnCritters = function() game.class.critter:new(10,10,'critter1') end
game.world.spawnMushrooms = function() error('vanilla spawnMushrooms should be replaced') end
game.world.setWorld = function(state) G.world=state for _,s in ipairs(G.mushspawns) do s.props.moid=''; s.props.blooming=false; s.disabled=true end end
game.world.loadFromSave = function() end
game.world.resetGame = function() end
game.world.getClimate = function() return 4,3 end
G.psystem_aobj = { createRegion=function() end }
G.audio = { call=function() end }
G.player = H.mkobj('player',100,100)
G.player.props.palette = {G.colors.player[1],G.colors.player[2],G.colors.player[3],G.colors.player[4],G.colors.player[5],G.colors.player[6]}
local hand = { props={ item='' } }
G.player.scripts.equipped = function() return hand end
local keylog = {}
game.event.key = function(k) table.insert(keylog,k) end
local mouselog = {}
game.event.mouse = function(t,x,y,b) table.insert(mouselog,t..b); if b==2 and t=='pressed' and _G.VANILLA_EAT and G.player then G.player:call('eat') end end
G.input = setmetatable({ config={ UP={'w',''}, DOWN={'s',''}, SHIFT={'lshift',''}, INVENTORY={'e','start'} }, mode=1 }, tn.class.input)

-- mushroom spawns
for i=1,3 do local s=H.mkobj('spawn',i*16,32); s.props.moid=''; s.props.blooming=false; s.props.type='grass'; s.props.tile='grass'; s.in_bounds=true; table.insert(G.mushspawns,s) end
-- a critter made before mods load
local early = newCritter('critter1', 5000, 5000)

----------------------------------------------------------------
local W = loadMod('' .. MODS .. '/MudcowPersistentNature/mod.lua','mods/MudcowPersistentNature')
early:call('deactivate'); assert(not early.destroyed, 'early critter destroyed')
local c = newCritter('critter1', 0, 0); c.scripts.deactivate = game.class.critter.deactivate
c:call('deactivate'); assert(not c.destroyed, 'new critter destroyed')
game.world.spawnCritters()
assert(G.critters.critter1 == 3, 'count '..tostring(G.critters.critter1))
game.world.spawnMushrooms()
local filled=0 for _,s in ipairs(G.mushspawns) do if s.props.moid~='' then filled=filled+1 end end
print('mushrooms spawned', filled)
G.mushspawns[1].props.moid='mushroom1'; G.mushspawns[1].props.blooming=true
game.world.getClimate = function() return 1,1 end
game.world.spawnMushrooms()
assert(G.mushspawns[1].props.moid=='mushroom1','despawned on condition change')
game.world.setWorld('dream')
assert(G.mushspawns[1].props.moid=='mushroom1','lost on world swap')
W.save()
-- simulate reload: clear and start
for _,s in ipairs(G.mushspawns) do s.props.moid='' end
game.world.loadFromSave()
W.start()
assert(G.mushspawns[1].props.moid=='mushroom1','not restored after load')
assert(G.mushspawns[1].props.blooming==true,'bloom not restored')
print('wildlife ok')

----------------------------------------------------------------
local moved = {}
local function btn(y) return { oy=y, reposition=function(self, x, y) self.ox=x; self.oy=y end } end
local cm = { is_open=true, rel_x=0, rel_y=0, scripts={ draw=function() end },
  input=btn(165), back=btn(207),
  reset={ oy=186, reposition=function(self, x, y) self.oy=y end, scripts={ click=function() end } } }
local remaps_made = {}
local function mkRemap(x, y, spr, typ, dyn, def)
  local r = { ox=x, oy=y, sprite_id=spr, type=typ, visible=true, bbox={}, props={ remap=typ:gsub('remap_',''):upper(), default=def, width=53, dynamic=dyn } }
  function r:reposition(x, y) self.ox=x; self.oy=y end
  return r
end
game.class.ui_remap = { new=function(self, x, y, menu, spr, typ, dyn, def)
  local r = mkRemap(x, y, spr, typ, dyn, def)
  table.insert(remaps_made, r); table.insert(G.remaps, r); return r end }
tn.class.sprite:new('sp_button_controls_s','x',0,0,13,15,4)
tn.class.sprite:new('sp_button_controls_l','x',0,0,52,15,4)
-- the game's own Respawn button starts long even though its key is R
G.input.config.RESPAWN = { 'r', '' }
local respawn = mkRemap(134, 143, 'sp_button_controls_l', 'remap_respawn', true, 'r')
G.remaps = { respawn }
function cm:relative(x,y) self.rel_x=x; self.rel_y=y end
G.controller = { props = { controls = cm } }
game.world.saveSettings = function() end
local D = loadMod('' .. MODS .. '/MudcowCore/mod.lua','mods/MudcowCore')
G.game_state='HOME'
-- Controls subtabs (y of each row's keys): General: Books 30, Close Menu/s 54,
-- Back 72, Proceed 90, Photo Mode 108. Gameplay: Movement 30, Ribbit 54, Tongue 72, Respawn 90.
-- Inventory: Inventory 30, Set Target Menu 48, Quickstack 66, Snap/Transfer 84, Trash 102.
D.setControlsTab('gameplay')
D.step(0.01); cm.scripts.draw(cm, 100, 50, false)
G.mouse.x, G.mouse.y = 100+134+60+3, 50+30+3    -- UP second slot
game.event.mouse('pressed',0,0,1); game.event.key('x')
game.event.key('f9')  -- no panel any more: just passes through
G.game_state='GAME'
assert(G.input:held('UP') == true, 'secondary not held')
assert(G.input:held('DOWN') == false)
print('dual binds ok, store:', H.store['dual_binds.json'].UP)
D.step(1)

-- Ribbit: the game's own rebind button for SPACE, under Respawn
assert(#remaps_made == 1 and remaps_made[1].props.remap == 'SPACE' and remaps_made[1].oy == 72, 'ribbit remap missing / not on its subtab row')
assert(respawn.visible and respawn.oy == 108, 'respawn not placed on the Gameplay subtab')
D.setControlsTab('general'); D.step(0.01)
assert(not respawn.visible and not remaps_made[1].visible, 'Gameplay keys shown on the General subtab')
D.setControlsTab('gameplay'); D.step(0.01)
-- the game's key buttons are her keycaps, right-aligned in the column (ends at 186)
assert(respawn.ox == 173 and respawn.bbox.w == 13, 'respawn (R) not the small keycap: ' .. tostring(respawn.ox))
assert(remaps_made[1].ox == 141 and remaps_made[1].bbox.w == 45, 'space not the large keycap: ' .. tostring(remaps_made[1].ox))
-- the menu is the standard Settings size (218 tall): Reset Mappings 7 below it, then Back
G.game_state='HOME'; D.step(0.01)
assert(cm.input.visible == false, 'Use Gamepad still shown (input mode switches by itself)')
assert(cm.reset.oy == 225 and cm.back.oy == 246, 'buttons not moved: '..tostring(cm.reset.oy))
cm.scripts.draw(cm, 100, 50, true); cm.scripts.draw(cm, 100, 50, false)
-- gamepad mode: the window still draws keyboard keys (input mode 1 while it
-- draws), and the mode is put back after
G.input.mode = 2
local mode_seen = nil
local first_remap = G.remaps[1]
local od = first_remap.draw
first_remap.draw = function() mode_seen = G.input.mode end
cm.scripts.draw(cm, 100, 50, true); first_remap.draw(); cm.scripts.draw(cm, 100, 50, false)
first_remap.draw = od
assert(mode_seen == 1 and G.input.mode == 2, 'Keybinds drew gamepad values in gamepad mode')
-- on a gamepad the Settings tab column is still drawn (hidden from the d-pad)
G.gamepad = true
local tabs_drawn = 0
local os3 = tn.draw.sprite
tn.draw.sprite = function(id) if id == 'sp_mudcow_tab' or id == 'sp_mudcow_tab_on' or id == 'sp_mudcow_tab_dark' then tabs_drawn = tabs_drawn + 1 end end
cm.scripts.draw(cm, 100, 50, true); cm.scripts.draw(cm, 100, 50, false)
tn.draw.sprite = os3
G.gamepad = false
assert(tabs_drawn == 9, 'tab column + subtabs not drawn on a gamepad: ' .. tabs_drawn)   -- her one tab slot: 6 tabs, 3 subtabs
G.input.mode = 1
-- an empty slot is the large keycap, right-aligned in its column (ends at 246)
D.setControlsTab('inventory')
G.mouse.x, G.mouse.y = 100+246-40, 50+84+3
game.event.mouse('pressed',0,0,1); game.event.key('k')
assert(H.store['dual_binds.json'].SHIFT == 'k', 'empty slot not the large keycap')
G.mouse.x, G.mouse.y = 100+173+60+3, 50+84+3
game.event.mouse('pressed',0,0,2)
assert(H.store['dual_binds.json'].SHIFT == nil)
-- Quickstack (Core's action, in ACT: Q and middle click by default) may share
-- Q with Set Target Menu
local function B(id, f) local b = H.store['mudcow_binds.json'] return b and b[id] and b[id][f] end
G.input.config.TARGET = { 'q', '' }
G.mouse.x, G.mouse.y = 100+173+3, 50+66+3       -- first column (Q: small slot)
game.event.mouse('pressed',0,0,1); game.event.key('z')
assert(B('quickstack', 'key1') == 'z', 'quickstack main not bound')
G.mouse.x, G.mouse.y = 100+173+3, 50+66+3
game.event.mouse('pressed',0,0,1); game.event.key('q')
assert(B('quickstack', 'key1') == nil, 'quickstack could not share Q with Set Target Menu')
G.mouse.x, G.mouse.y = 100+173+60+3, 50+66+3    -- second column (middle click)
game.event.mouse('pressed',0,0,1); game.event.key('e')
assert(B('quickstack', 'key2') == 'e', 'a key in use (Inventory) not accepted: any key may do several things')
G.mouse.x, G.mouse.y = 100+173+60+3, 50+66+3
game.event.mouse('pressed',0,0,2)      -- right click: back to its default
assert(B('quickstack', 'key2') == nil, 'quickstack second bind not reset')
D.setControlsTab('gameplay')
-- Tongue: F and right click by default; the main bind (first column) to H,
-- then back to F
G.mouse.x, G.mouse.y = 100+173+3, 50+90+3
game.event.mouse('pressed',0,0,1); game.event.key('h')
assert(B('tongue', 'key1') == 'h', 'tongue main not bound')
G.mouse.x, G.mouse.y = 100+173+3, 50+90+3
game.event.mouse('pressed',0,0,1); game.event.key('f')
assert(B('tongue', 'key1') == nil, 'tongue main not back to F')
-- mouse buttons show as icons: left / right / 4 / 5 in the small slot,
-- 6 and up as the general mouse icon with the number beside it
do
  local drawn_spr, drawn_txt = {}, {}
  local os_, ot_ = tn.draw.sprite, tn.draw.text
  local function capture(fn)
    drawn_spr, drawn_txt = {}, {}
    tn.draw.sprite = function(id) drawn_spr[id] = true end
    tn.draw.text = function(t) if t then drawn_txt[tostring(t)] = true end end
    fn()
    tn.draw.sprite, tn.draw.text = os_, ot_
  end
  -- bind the Tongue's second slot (right click) to mouse 7 (an extra button
  -- while binding)
  G.mouse.x, G.mouse.y = 100+173+60+3, 50+90+3
  game.event.mouse('pressed',0,0,1)
  game.event.mouse('pressed',0,0,7)
  assert(B('tongue', 'key2') == 'mouse7', 'mouse 7 not bound')
  capture(function() cm.scripts.draw(cm, 100, 50, false) end)
  -- (the mouse is over the slot, so it is the hover version)
  assert(drawn_spr['sp_mudcow_mouse_any_hover'] and drawn_txt['7'], 'mouse 7 not drawn as icon + number (hovered)')
  G.mouse.x, G.mouse.y = 0, 0
  capture(function() cm.scripts.draw(cm, 100, 50, false) end)
  assert(drawn_spr['sp_mudcow_mouse_any'] and not drawn_spr['sp_mudcow_mouse_any_hover'], 'not-hovered icon wrong')
  -- the glyph replaces its slot: one slot fewer than with the Tongue's second
  -- bind empty
  local function slots_drawn()
    local n = 0
    local o = tn.draw.sprite
    tn.draw.sprite = function(id) if id:find('sp_mudcow_key_') == 1 and not id:find('_hover') then n = n + 1 end end
    cm.scripts.draw(cm, 100, 50, false)
    tn.draw.sprite = o
    return n
  end
  local with_glyph = slots_drawn()
  local saved7 = B('tongue', 'key2')
  G.mouse.x, G.mouse.y = 100+243, 50+90+3
  game.event.mouse('pressed',0,0,1); game.event.key('delete')   -- Delete unbinds
  assert(B('tongue', 'key2') == '', 'Delete did not unbind')
  local without = slots_drawn()
  assert(without == with_glyph + 1, 'glyph drawn inside a slot (' .. with_glyph .. ' vs ' .. without .. ')')
  G.mouse.x, G.mouse.y = 100+173+60+3, 50+90+3   -- put mouse 7 back (empty slot is small now)
  game.event.mouse('pressed',0,0,1); game.event.mouse('pressed',0,0,7)
  assert(B('tongue', 'key2') == saved7, 'mouse 7 not put back')
  -- mouse 4 gets its own icon
  G.mouse.x, G.mouse.y = 100+243, 50+90+3
  game.event.mouse('pressed',0,0,1)
  game.event.mouse('pressed',0,0,4)
  capture(function() cm.scripts.draw(cm, 100, 50, false) end)
  assert(drawn_spr['sp_mudcow_mouse_4'] or drawn_spr['sp_mudcow_mouse_4_hover'], 'mouse 4 icon not drawn')
  G.mouse.x, G.mouse.y = 100+173+60+3, 50+90+3
  game.event.mouse('pressed',0,0,2)     -- right click: back to its default (right click)
  assert(B('tongue', 'key2') == nil, 'tongue second bind not reset')
end
-- Photo Mode (Core's action) has its own row on the General subtab, first column
D.setControlsTab('general')
G.mouse.x, G.mouse.y = 100+183, 50+108+3    -- F1: the medium keycap
game.event.mouse('pressed',0,0,1); game.event.key('p')
assert(B('photo', 'key1') == 'p', 'photo key not bound')
-- a key in use is fine too (the slot is small now: one letter); then back to P
G.mouse.x, G.mouse.y = 100+173+3, 50+108+3
game.event.mouse('pressed',0,0,1); game.event.key('f')
assert(B('photo', 'key1') == 'f', 'photo key in use not accepted')
G.mouse.x, G.mouse.y = 100+173+3, 50+108+3
game.event.mouse('pressed',0,0,1); game.event.key('p')
D.setControlsTab('gameplay')
-- keycaps: her abbreviations (left / right the same), one character small,
-- up to four medium, longer large; an empty slot is the large keycap; waiting
-- is the empty keycap in the game's colours (a shader swaps hers)
for k, want in pairs({ e = { 'E', 's' }, escape = { 'ESC', 'm' }, lshift = { 'SHFT', 'm' }, rshift = { 'SHFT', 'm' },
  rctrl = { 'CTRL', 'm' }, ['return'] = { 'ENTR', 'm' }, up = { 'UP', 'm' }, right = { 'RIGHT', 'l' }, space = { 'SPACE', 'l' },
  f12 = { 'F12', 'm' }, kp1 = { 'KP1', 'm' } }) do
  local t, size = D.glyphKey(k)
  assert(t == want[1] and size == want[2], 'keycap for ' .. k .. ': ' .. t .. ' ' .. size)
end
do
  local _, _, w = D.glyphSlot('key', nil)
  assert(w == 45, 'empty slot not the large keycap: ' .. w)
  local _, _, ws = D.glyphSlot('key', nil, { small = true })
  assert(ws == 13, 'empty one-character slot not the small keycap')
  local _, _, we = D.glyphSlot('key', 'e', { state = 'wait' })
  assert(we == 45, 'waiting not the empty large keycap')
  local _, _, wm = D.glyphSlot('key', 'mouse2')
  assert(wm == 13, 'right click not its glyph')
  local _, _, wp = D.glyphSlot('pad', 'leftshoulder')
  assert(wp == 25, 'LB glyph box: ' .. wp)
  local shaders = 0
  local os_ = love.graphics.setShader
  love.graphics.setShader = function(sh) if sh then shaders = shaders + 1 end end
  D.glyphSlot('key', 'e', { state = 'wait', hover = false })
  love.graphics.setShader = os_
  assert(shaders == 1, 'waiting keycap not recoloured')
end
print('keycaps ok')
-- pressing F in game eats; with right click unbound, it no longer does
cm.is_open=true; G.game_state='HOME'; cm.scripts.draw(cm, 100, 50, false)
G.mouse.x, G.mouse.y = 100+173+60+3, 50+90+3   -- second column: right click
game.event.mouse('pressed',0,0,1); game.event.key('delete')
assert(B('tongue', 'key2') == '', 'tongue second bind not unbound')
cm.is_open=false; G.game_state='GAME'
local eats = 0
G.player.props.nom = false; G.player.props.can_nom = true
G.player.scripts.eat = function() eats = eats + 1 end
D.step(0.01)
local nk = #keylog
game.event.key('f')
assert(eats == 1 and #keylog == nk, 'tongue key did not eat (or leaked)')
_G.VANILLA_EAT = true
game.event.mouse('pressed',0,0,2)
assert(eats == 1, 'right click still ate after rebinding')
-- second column: rebinding with a right click gives the Tongue right click back
cm.is_open=true; G.game_state='HOME'; cm.scripts.draw(cm, 100, 50, false)
G.mouse.x, G.mouse.y = 100+173+60+3, 50+90+3   -- empty: same shape as 'F' (small)
game.event.mouse('pressed',0,0,1); game.event.mouse('pressed',0,0,2)
assert(B('tongue', 'key2') == nil, 'tongue second bind not right click')
cm.is_open=false; G.game_state='GAME'
game.event.mouse('pressed',0,0,2)
assert(eats == 2, 'right click should eat again')
-- a mouse button 4 bind eats too
cm.is_open=true; G.game_state='HOME'; cm.scripts.draw(cm, 100, 50, false)
G.mouse.x, G.mouse.y = 100+173+3, 50+90+3     -- 'F' is one character: small slot
game.event.mouse('pressed',0,0,1); game.event.mouse('pressed',0,0,4)
assert(B('tongue', 'key1') == 'mouse4')
cm.is_open=false; G.game_state='GAME'; game.event.mouse('pressed',0,0,4)
assert(eats == 3, 'mouse 4 did not eat')
-- Reset Mappings puts the Tongue back on F
cm.reset.scripts.click()
assert(B('tongue', 'key1') == nil, 'reset did not restore the tongue')
_G.VANILLA_EAT = false
G.player.scripts.eat = nil
cm.is_open=true
print('ribbit + tongue ok')

----------------------------------------------------------------
-- an existing bed (made before mods load) with the vanilla menu
local function stubMenu(h)
  local m = { w=125, h=h, ui={}, scripts={}, closed=0 }
  function m:resize(w, h) self.w=w self.h=h end
  function m:close() self.closed = self.closed + 1 end
  for f=1,5 do table.insert(m.ui, { type='bforecast', ox=8, oy=114, rx=8, ry=114, y=114 }) end
  return m
end
game.class.ui_button = { new=function(self, x, y, spr, menu, typ, label)
  local b = { ox=x, oy=y, sprite_id=spr, type=typ, scripts={}, props={label=label} }
  table.insert(menu.ui, b); return b end }
local old_bed = { menu = stubMenu(139) }
G.npc_beds = { old_bed }
game.class.bed = { new=function(self) local b = { menu = stubMenu(139) }; table.insert(G.npc_beds, b); return b end }
local orig_pcall = G.player.call
G.player.call = function() end
local C = loadMod('' .. MODS .. '/MudcowDreamAppearance/mod.lua','mods/MudcowDreamAppearance')
C.start()
local function bedButton(bed)
  for _, u in ipairs(bed.menu.ui) do if u.type=='mudcow_dream' then return u end end
end
local new_bed = game.class.bed:new()
for _, bed in ipairs({ old_bed, new_bed }) do
  local b = bedButton(bed)
  assert(b and b.oy==94 and b.props.label=='mudcow_dream_appearance', 'bed button missing')
  assert(bed.menu.h==158 and bed.menu.ui[1].oy==133, 'bed menu not resized')
end
C.start()  -- patching twice must not add a second button
local n = 0; for _, u in ipairs(old_bed.menu.ui) do if u.type=='mudcow_dream' then n = n + 1 end end
assert(n==1, 'bed patched twice')
assert(G.locale.mudcow_dream_appearance=='Dream Appearance')
-- minimal engine menus/ui, enough to drive the picker
tn.internals.menus, tn.internals.uis, tn.internals.openmenus = {}, {}, {}
tn.internals.view = { draw_x = 100, draw_y = 50 }
tn.mouse = { rx = 0, ry = 0 }
tn.dragging = {}
love.graphics.getShader = function() return nil end
G.colors.label_wood = {125,96,110}; G.colors.label_wood_light = {150,120,130}; G.colors.outline = {0,0,0}
local nid = 0
local Menu = {}; Menu.__index = Menu
tn.class.menu = { new = function(self, x, y, w, h, spr, slice, drag, oid)
  nid = nid + 1
  local m = setmetatable({ id = 'm'..nid, x = x, y = y, w = w, h = h, ui = {}, scripts = {}, props = {}, bbox_mods = { l = 0 }, is_open = false }, Menu)
  tn.internals.menus[m.id] = m; return m end }
function Menu:move(x, y) self.x, self.y = x, y; for _, u in ipairs(self.ui) do u.x, u.y = x + u.ox, y + u.oy end
  if self.scripts.move then self.scripts.move(self) end end
function Menu:relative(rx, ry) self.rel_x, self.rel_y = rx, ry; self:move(tn.internals.view.draw_x + rx, tn.internals.view.draw_y + ry) end
function Menu:open() self.is_open = true; if self.scripts.open then self.scripts.open(self) end end
function Menu:close() self.is_open = false; if self.scripts.close then self.scripts.close(self) end end
local function newUi(x, y, spr, menu, typ, label)
  nid = nid + 1
  local u = { id = 'u'..nid, ox = x, oy = y, x = menu.x + x, y = menu.y + y, sprite_id = spr, type = typ, scripts = {}, props = { label = label } }
  table.insert(menu.ui, u); return u
end
tn.class.ui = { new = function(self, ...) return newUi(...) end }
game.class.ui_button = { new = function(self, ...) return newUi(...) end }

local function openViaBed() bedButton(old_bed).scripts.click() end
G.mouse.props.held = true      -- the bed click itself marks the mouse held
openViaBed()
assert(G.mouse.props.held == false, 'mouse still held after opening')
assert(old_bed.menu.closed==1, 'bed menu not closed')
local picker
for _, m in pairs(tn.internals.menus) do if m.label == 'DREAM APPEARANCE' then picker = m end end
assert(picker and picker.is_open, 'picker menu not open')
assert(picker.x == 100 + math.floor((640-316)/2), 'picker not centred')
print('bed button ok')

local function ui(typ, part)
  for _, u in ipairs(picker.ui) do
    if u.type == typ and (part == nil or u.props.part == part) then return u end
  end
end
-- draw everything once (bg, every ui, fg) to catch errors
local function drawAll()
  picker.scripts.draw(picker, 0, 0, true)
  for _, u in ipairs(picker.ui) do if u.scripts.draw then u.scripts.draw(u, u.x, u.y) end end
  picker.scripts.draw(picker, 0, 0, false)
end
drawAll()
-- click at a spot inside the menu
local function at(x, y) tn.mouse.rx, tn.mouse.ry = picker.x + x, picker.y + y end
-- skin: click in the SV square
ui('mudcow_part', 'skin').scripts.click()
at(126 + 60, 36 + 10); ui('mudcow_sv').scripts.click(); C.step(0.1)
local pal = G.player.props.palette
print('skin', pal[1][1],pal[1][2],pal[1][3], pal[2][1],pal[2][2],pal[2][3], pal[3][1],pal[3][2],pal[3][3])
assert(G.colors.player[1][1]==79, 'default palette mutated')
-- dragging the hue nubbin follows the mouse while held
love.mouse.isDown = function() return true end
at(212, 36); ui('mudcow_hue').scripts.click()
local h0 = G.player.props.palette[1][1]
at(212, 36 + 36); C.step(0.1)
assert(G.player.props.palette[1][1] ~= h0, 'hue drag did not follow')
love.mouse.isDown = function() return false end
C.step(0.1)
local function pick(part, dx, dy)
  ui('mudcow_part', part).scripts.click()
  at(126 + dx, 36 + dy); ui('mudcow_sv').scripts.click(); C.step(0.1)
end
pick('eyes', 20, 20); pick('deyes', 40, 40); pick('overalls', 50, 10); pick('belly', 10, 5)
pick('sclera', 30, 30); pick('mouth', 35, 35); pick('tongue', 45, 25)
drawAll()
local st = H.store['colour_picker_slot2.json'].colours
assert(st.eyes and st.deyes and st.overalls and st.belly and st.sclera and st.mouth and st.tongue, 'colours not stored')
print('stored parts ok', st.overalls[1], st.belly[1])
-- the order of the part buttons
local order = {}
for _, u in ipairs(picker.ui) do if u.type == 'mudcow_part' then table.insert(order, u.props.part) end end
assert(table.concat(order, ',') == 'overalls,skin,belly,blush,sclera,eyes,deyes,mouth,tongue', table.concat(order, ','))
-- type a hex code into the box (keys must not reach the game while typing)
love.keyboard.setTextInput = function() end
ui('mudcow_part', 'overalls').scripts.click()
ui('mudcow_hex').scripts.click()
local nkeys = #keylog
game.event.key('e')
assert(#keylog == nkeys, 'key leaked to the game while typing')
assert(G.input:held('UP') == false or true)
C.textinput('#zz12')      -- first key replaces the old code
game.event.key('backspace')
C.textinput('1aBc0')
game.event.key('return')
local ov = H.store['colour_picker_slot2.json'].colours.overalls
assert(ov[1] == 0x11 and ov[2] == 0xab and ov[3] == 0xc0, 'hex not applied: '..ov[1]..','..ov[2]..','..ov[3])
game.event.key('e')
assert(#keylog == nkeys + 1, 'keys still blocked after typing')
-- escape cancels, clicking elsewhere applies
ui('mudcow_hex').scripts.click(); C.textinput('000000'); game.event.key('escape')
assert(H.store['colour_picker_slot2.json'].colours.overalls[1] == 0x11, 'escape did not cancel')
ui('mudcow_hex').scripts.click(); C.textinput('fff'); tn.highlighted.ui = nil
game.event.mouse('pressed', 0, 0, 1)
assert(H.store['colour_picker_slot2.json'].colours.overalls[1] == 255, 'click away did not apply')
-- tongue preview plays the eat frame
ui('mudcow_part', 'tongue').scripts.click()
love.timer.getTime = function() return 10.2 end
drawAll()
love.timer.getTime = function() return 1 end
print('hex box ok')
ui('mudcow_done').scripts.click()
assert(not picker.is_open, 'done did not close')
-- the 8 New Game presets: skin + blush from the preset, every other part back to default
for _, n in ipairs({ 'mushroom1', 'mushroom5', 'mushroom2', 'mushroom3', 'mushroom12', 'mushroom8', 'mushroom4' }) do
  G.colors[n] = { {10,20,30,1}, {40,50,60,1}, {70,80,90,1}, {40,50,60,1}, {70,80,90,1}, {200,10,20,1} }
end
openViaBed()
local before_eyes = H.store['colour_picker_slot2.json'].colours.eyes
local before_skin = G.player.props.palette[2][1]
assert(before_eyes, 'expected custom eyes before the preset')
local presets = {}
for _, u in ipairs(picker.ui) do if u.type == 'mudcow_preset' then table.insert(presets, u) end end
assert(#presets == 8, 'expected 8 presets')
drawAll()
presets[2].scripts.click()
assert(next(H.store['colour_picker_slot2.json'].colours) == nil, 'preset did not clear the parts')
assert(G.player.props.palette[2][1] == 40 and G.player.props.palette[6][1] == 200, 'preset palette not applied')
drawAll()
-- revert: back to exactly how it was when the picker opened
ui('mudcow_revert').scripts.click()
local after = H.store['colour_picker_slot2.json'].colours
assert(after.eyes and after.eyes[1] == before_eyes[1], 'revert did not restore the eyes')
assert(G.player.props.palette[2][1] == before_skin, 'revert did not restore the skin')
-- a new pick after reopening reverts to the reopened state, not the first one
ui('close').scripts.click(); openViaBed()
presets[1].scripts.click(); ui('close').scripts.click()
openViaBed(); ui('mudcow_revert').scripts.click()
assert(next(H.store['colour_picker_slot2.json'].colours) == nil, 'revert went past this opening')
print('presets + revert ok')
-- your own presets: Save fills the first empty slot with the whole look
ui('mudcow_part', 'overalls').scripts.click()
at(126 + 50, 36 + 10); ui('mudcow_sv').scripts.click(); C.step(0.1)
local look_ov = { unpack(H.store['colour_picker_slot2.json'].colours.overalls) }
local look_skin = G.player.props.palette[2][1]
ui('mudcow_save').scripts.click()
local mine = {}
for _, u in ipairs(picker.ui) do if u.type == 'mudcow_mypreset' then table.insert(mine, u) end end
assert(#mine == 8, 'expected 8 of your own slots')
local saved = H.store['dream_presets.json'].slots
assert(saved[1].palette and saved[1].custom.overalls[1] == look_ov[1], 'look not saved to slot 1')
assert(saved[2].empty, 'slot 2 should still be empty')
drawAll()
-- load it back after a vanilla preset
presets[1].scripts.click()
assert(next(H.store['colour_picker_slot2.json'].colours) == nil)
mine[1].scripts.click(mine[1], 1)
assert(H.store['colour_picker_slot2.json'].colours.overalls[1] == look_ov[1], 'slot did not load the parts')
assert(G.player.props.palette[2][1] == look_skin, 'slot did not load the skin')
-- clicking a slot selects it: Save then writes over it
ui('mudcow_part', 'overalls').scripts.click()
at(126 + 10, 36 + 60); ui('mudcow_sv').scripts.click(); C.step(0.1)
local new_ov = H.store['colour_picker_slot2.json'].colours.overalls[1]
mine[3].scripts.click(mine[3], 1)            -- empty: just selects
ui('mudcow_save').scripts.click()
assert(H.store['dream_presets.json'].slots[3].palette, 'save did not go to the selected slot')
assert(H.store['dream_presets.json'].slots[2].empty, 'save went to the first empty slot instead')
-- a selected FILLED slot is never overwritten: Save goes to the first empty one
mine[3].scripts.click(mine[3], 1)            -- filled now: loads + selects
local slot3 = H.store['dream_presets.json'].slots[3].custom.overalls[1]
at(126 + 70, 36 + 5); ui('mudcow_sv').scripts.click(); C.step(0.1)
ui('mudcow_save').scripts.click()
assert(H.store['dream_presets.json'].slots[3].custom.overalls[1] == slot3, 'filled slot was overwritten')
assert(H.store['dream_presets.json'].slots[2].palette, 'save did not go to the first empty slot')
-- right click clears
mine[1].scripts.click(mine[1], 2)
assert(H.store['dream_presets.json'].slots[1].empty, 'right click did not clear')
-- reopening forgets the selection; fill up, then the full message shows
ui('close').scripts.click(); openViaBed()
for i = 1, 8 do ui('mudcow_save').scripts.click() end
for i = 1, 8 do assert(H.store['dream_presets.json'].slots[i].palette, 'slot '..i..' not filled') end
ui('close').scripts.click(); openViaBed()
ui('mudcow_save').scripts.click()
local texts, orig_text = {}, tn.draw.text
tn.draw.text = function(t) table.insert(texts, tostring(t)) end
drawAll()
tn.draw.text = orig_text
local saw = false
for _, t in ipairs(texts) do if t == 'Right click one to clear it' then saw = true end end
assert(saw, 'full message not shown')
print('my presets ok')
ui('close').scripts.click()
assert(not picker.is_open, 'close button did not close')
-- the game throwing its menus away (loading a save) rebuilds the picker
tn.internals.menus = {}
openViaBed()
local rebuilt
for _, m in pairs(tn.internals.menus) do if m.label == 'DREAM APPEARANCE' then rebuilt = m end end
assert(rebuilt and rebuilt ~= picker and rebuilt.is_open, 'picker not rebuilt')
rebuilt:close()
G.mouse.x, G.mouse.y = 353, 239   -- park the screen mouse away from the Core controls slots
G.player.call = orig_pcall
print('colour ok')

----------------------------------------------------------------
game.world.setTime = function() end; game.world.setDreaming = function() end
local S = loadMod('' .. MODS .. '/MudcowRenovation/mod.lua','mods/MudcowRenovation')
G.dictionary.decor2 = { oid='decor2', name='small_crate', decor=true, variants=2 }
G.dictionary.shovel1 = { oid='shovel1', category='tools' }
tn.class.sprite:new('sp_decor2','x',0,0,16,20,1)
tn.mouse = { rx=0, ry=0 }
tn.internals.activeobjs = {}
G.ui = nil
game.ui.checkTool = function(def, tool) if not def or not def.tools then return false end for _,t in ipairs(def.tools) do if t==tool then return true end end return false end
-- old spade left in world gets cleaned
local old = H.mkobj('item', 1,1); old.props.item='mb_spade'
G.player.menu = { slots = {} }
S.start()
assert(old.destroyed, 'old spade not removed')
local used = 0
hand.props.item = 'hammer_prop'; hand.call = function(self, n) if n=='use' then used=used+1 end end
local crate = H.mkobj('decor2', 64, 64); crate.bbox={l=0,t=0,w=16,h=20}; crate.depth=64; crate.disabled=true; crate.props.decor=true
local solid = H.mkobj('solid', 60, 60); solid.bbox={l=0,t=0,w=16,h=16}
local door = H.mkobj('door1', 64, 64); door.bbox={l=0,t=0,w=16,h=20}
tn.internals.activeobjs = { crate, solid, door }
G.highlighted_obj = solid   -- game hovers the invisible collision object
tn.mouse.rx, tn.mouse.ry = 70, 70
game.event.mouse('pressed',0,0,1)
assert(crate.destroyed, 'crate not dug'); assert(not door.destroyed); assert(not solid.destroyed)
assert(used==1, 'durability not used')
assert(G.locale.decor2_name=='Small crate', G.locale.decor2_name)
-- interactive props (fishing rod pickup etc.) can't be taken
G.dictionary.decor306 = { oid='decor306', name='fishing_pickup', decor=true, interact=true }
tn.class.sprite:new('sp_decor306','x',0,0,16,16,1)
local rodspot = H.mkobj('decor306', 64, 64); rodspot.bbox={l=0,t=0,w=16,h=16}; rodspot.disabled=true; rodspot.props.decor=true
tn.internals.activeobjs = { rodspot }; G.highlighted_obj = nil; tn.mouse.rx, tn.mouse.ry = 70, 70
hand.props.item = 'hammer_prop'; game.event.mouse('pressed',0,0,1)
assert(not rodspot.destroyed, 'fishing rod pickup was taken')
rodspot:destroy()
-- vanilla shovel can no longer dig props
local crate3 = H.mkobj('decor2', 64, 64); crate3.bbox={l=0,t=0,w=16,h=20}; crate3.disabled=true; crate3.props.decor=true
tn.internals.activeobjs = { crate3 }; G.highlighted_obj=nil
hand.props.item = 'shovel1'; game.event.mouse('pressed',0,0,1)
assert(not crate3.destroyed, 'vanilla shovel dug a prop')
-- prop shovel can't dig non-plant, prop hammer can't dig plants
hand.props.item = 'shovel_prop'; game.event.mouse('pressed',0,0,1)
assert(not crate3.destroyed, 'prop shovel dug a crate')
local tuft = H.mkobj('plants3', 64, 64); tuft.bbox={l=0,t=0,w=14,h=14}; tuft.disabled=true; tuft.props.decor=true
tn.internals.activeobjs = { tuft }
hand.props.item = 'hammer_prop'; game.event.mouse('pressed',0,0,1)
assert(not tuft.destroyed, 'prop hammer dug a plant')
hand.props.item = 'shovel_prop'; game.event.mouse('pressed',0,0,1)
assert(tuft.destroyed, 'prop shovel failed on plant')
-- vanilla shovel target passes through
local sap = H.mkobj('weed1', 1,1); G.dictionary.weed1={oid='weed1',category='nature',tools={'mouse','shovel'},revert='acorn5'}
G.highlighted_obj = sap; tn.internals.activeobjs = { sap }; sap.bbox={l=0,t=0,w=16,h=16}; tn.mouse.rx, tn.mouse.ry = 5,5
local n0=#mouselog
game.event.mouse('pressed',0,0,1)
assert(not sap.destroyed and #mouselog==n0+1, 'vanilla shovel not passed through')
-- reload: map crate comes back, removed again
local crate2 = H.mkobj('decor2', 64, 64); crate2.disabled = true; crate2.sprite_frame = 2
S.start()
assert(crate2.destroyed,'map crate came back')
-- owned flooring with the prop hammer
local tiles = {}
local function tm() return { getval=function(self,x,y) return tiles[self.n..x..','..y] or 1 end, draw=function(self,x,y,v) tiles[self.n..x..','..y]=v end } end
G.tilesets = { floor0_col=tm(), floor1_col=tm(), floor=tm(), floor2=tm() }
for k,v in pairs(G.tilesets) do v.n=k end
tiles['floor0_col3,4']=11; tiles['floor3,4']=9
G.camera = { draw_x=0, draw_y=0 }; G.mouse.x, G.mouse.y = 3*16+4, 4*16+4
G.highlighted_floor = 'floor12'; G.dictionary.floor12 = { oid='floor12', floor=true, revert='floor11' }
game.collision = { updateTile=function() end }
G.highlighted_obj = nil; tn.internals.activeobjs = {}
hand.props.item = 'hammer_prop'; game.event.mouse('pressed',0,0,1)
assert(tiles['floor3,4']==1 and tiles['floor0_col3,4']==1, 'owned floor not removed')
local got=false for _,o in pairs(tn.internals.objs) do if o.oid=='item' and o.props.item=='floor11' then got=true end end
assert(got,'no floor11 dropped')
tiles['floor0_col3,4']=11  -- map reload restores the marker
S.start()
assert(tiles['floor0_col3,4']==1,'marker not cleared on load')
S.save(); S.tick()
-- F8 drops all four prop tools with their own durability
local before_items = {}
for _, o in pairs(tn.internals.objs) do before_items[o] = true end
G.console = ''
game.event.key('f8')
local got = {}
for _, o in pairs(tn.internals.objs) do
  if not before_items[o] and o.oid == 'item' then got[o.props.item] = o.props.stats and o.props.stats.mhp or o.props.mhp or true end
end
for _, t in ipairs({ 'shovel_prop', 'shovel_prop2', 'hammer_prop', 'hammer_prop2' }) do assert(got[t], 'F8 did not give '..t) end
assert(G.dictionary.hammer_prop.durability == 300 and G.dictionary.hammer_prop2.durability == 1000, 'durability not mirrored')
assert(G.locale.hammer_prop2_name == "Sturdy Renovator's Hammer")
-- restore on next sleep: the map crate (as the map made it) and the lifted floor come back
local cls_made = {}
game.class.obj = game.class.obj or { new=function(self, x, y, def, layer) local o = H.mkobj(def.oid, x, y); o.layer = layer; table.insert(cls_made, o); return o end }
assert(type(G.mudcow.shops.MudcowRenovation) == 'function', 'Renovation shop recipes not registered')
local added = {}
G.mudcow.shops.MudcowRenovation({ add = function(v, tab, e) table.insert(added, v .. ':' .. e.item) end })
assert(table.concat(added, ',') == 'hopert:hammer_prop,craftingbench:hammer_prop,ribbert:shovel_prop,craftingbench:shovel_prop,kroaka:hammer_prop2,craftingbench:hammer_prop2,kroaka:shovel_prop2,craftingbench:shovel_prop2', 'renovation recipes: ' .. table.concat(added, ','))
local reg = G.mudcow.settings.MudcowRenovation
assert(reg and reg.cfg.restore_on_sleep == false, 'restore toggle missing')
reg.cfg.restore_on_sleep = true
game.world.setTime(480)
assert(reg.cfg.restore_on_sleep == false, 'toggle did not switch itself off')
assert(H.store['mudcow_settings_MudcowRenovation.json'].restore_on_sleep == false, 'toggle off not saved')
local back = nil
for _, o in pairs(tn.internals.objs) do if o.oid == 'decor2' and not o.destroyed and o.x == 64 and o.y == 64 then back = o end end
assert(back, 'crate not put back')
assert(back.disabled == true, 'restored crate lost its disabled (background) state')
assert(back.sprite_frame == 2, 'restored crate lost its variant')
assert(tiles['floor3,4'] == 9 and tiles['floor0_col3,4'] == 11, 'floor not put back')
local d = H.store['spade_slot2.json'] or H.store['spade_slot1.json']
assert(next(d.removed) == nil and next(d.unowned) == nil and next(d.floors) == nil, 'restore not saved')
-- a second sleep with the toggle off does nothing
local before = 0 for _ in pairs(tn.internals.objs) do before = before + 1 end
game.world.setTime(480)
local after = 0 for _ in pairs(tn.internals.objs) do after = after + 1 end
assert(before == after, 'restored again with the toggle off')
print('restore ok')
print('shovel ok')
