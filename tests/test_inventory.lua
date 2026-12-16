-- inventory first (pickups and shift-clicks fill slots 11-30 before the hotbar)
-- and hotbar auto refill (same item from the inventory, most worn tool first)
local G = game.g
local H = _H
game.event.key = function() end
game.event.mouse = function() end
game.world.saveSettings = function() end
G.input = setmetatable({ config = { UP = { 'w', '' } }, mode = 1 }, tn.class.input)
G.audio = { call = function() end }
G.controller = { props = {} }
G.slot_max = 999
G.dictionary.log = { oid = 'log' }
G.dictionary.reeds = { oid = 'reeds' }
G.dictionary.axe1 = { oid = 'axe1', singular = true }

-- player slots with the game's slot methods (set / clear / incr / decr / use)
local function slot(index)
  local s = { props = { item = '', count = 0, stats = {}, type = index == 1 and 'none' or '', index = index }, scripts = {} }
  function s:call(name, ...) return self.scripts[name](self, ...) end
  s.scripts.set = function(self, item, count, stats) self.props.item, self.props.count, self.props.stats = item, count or 0, stats or {} end
  s.scripts.clear = function(self) self.props.item, self.props.count, self.props.stats = '', 0, {} end
  s.scripts.incr = function(self, n) self.props.count = self.props.count + n end
  s.scripts.decr = function(self, n)
    n = n or 1
    if self.props.count > 0 then
      self.props.count = self.props.count - n
      if self.props.count <= 0 then self.props.item, self.props.count, self.props.stats = '', 0, {} end
    end
  end
  s.scripts.use = function(self, n)
    n = n or 1
    if self.props.stats.hp then
      self.props.stats.hp = self.props.stats.hp - n
      if self.props.stats.hp <= 0 then self:call('clear') end
    end
  end
  return s
end
local pmenu = { slots = {} }
for i = 1, 30 do pmenu.slots[i] = slot(i) end
G.player = { menu = pmenu, props = {}, x = 0, y = 0,
  call = function(self, n) if n == 'equipped' then return { props = { item = '' } } end end }
local S = pmenu.slots

-- the game's addSlot, cut down: top up matching stacks, then the first free slot
game.ui.addSlot = function(src, menu, range, fake, use_output)
  local a, b = 1, #menu.slots
  if range then a, b = range[1], range[2] end
  local item, count, stats = src.props.item, src.props.count, src.props.stats
  local added = false
  for m = a, b do
    local ms = menu.slots[m]
    if ms.props.item == item and G.dictionary[item].singular ~= true and ms.props.count < G.slot_max then
      local allowed = G.slot_max - ms.props.count
      if count > allowed then ms:call('set', item, G.slot_max); count = count - allowed; added = true
      else ms:call('incr', count); count = 0; added = true; break end
    end
  end
  for m = a, b do
    local ms = menu.slots[m]
    if ms.props.item == '' and not added and ms.props.type == '' then
      ms:call('set', item, count, stats); added = true; count = 0; break
    end
  end
  if fake == nil then
    if count == 0 then if added then src:call('clear') end else src:call('set', item, count) end
  else
    return count, added
  end
end

-- the game's Set Target Menu code (Q): with nothing hovered it quick-stores
-- into crates nearby; Quickstack is set to Z here
G.input.config.TARGET = { 'q', '' }
H.store['mudcow_binds.json'] = { quickstack = { key1 = 'z' } }
local stored = 0
game.ui.quickStore = function(crate) stored = stored + 1 end
game.event.key = function(k)
  if k == 'q' and G.highlighted_menu == nil and G.highlighted_ui == nil then
    game.ui.quickStore({ oid = 'crate1' })
  end
end
-- the game's gamepad switch: gamepad mode while settings.joystick is connected
G.settings.joystick = 'OLD'
local seen_joystick = 'unset'
game.gamepad = { findJoysticks = function() seen_joystick = G.settings.joystick end,
  -- the game's picker: on a pad only stones count
  setHighlighted = function()
    _NUDGE_SEEN = G.joystick and G.joystick:getGamepadAxis('triggerleft')
    -- the game polls the triggers in here (reads 0 while Core hides them)
    if G.joystick then game.event.gamepad('released', G.joystick, 'triggerright') end
    -- the game re-presses a held A (on a timer) if it's still down
    if G.joystick and _HOLD_A and G.joystick:isGamepadDown('a') then game.event.gamepad('pressed', G.joystick, 'a') end
    local best = nil
    for _, o in ipairs(_TARGETS or {}) do
      local ok = not o.disabled
      if G.player.props.onpad and not o.oid:find('stepstone') then ok = false end
      if ok and not best then best = o end
    end
    G.highlighted_obj = best
  end }
-- lily pad stones (the game's own picker: options sorted by distance)
local hopped_to = nil
local stone_up, stone_right = nil, nil
local function stone(x, y)
  local o = { x = x, y = y, bbox = { l = 0, t = 0, w = 16, h = 16 }, props = {}, scripts = {} }
  o.scripts.draw = function(self) _STONE_PROMPTS = (_STONE_PROMPTS or 0) + #(G.stepstone_options or {}) end
  return o
end
game.collision = {
  setStepstones = function()
    stone_up, stone_right = stone(100, 40), stone(160, 100)
    G.stepstone_options = { stone_right, stone_up }
  end,
  useStepstone = function(o) hopped_to = o end,
}
local game_stone_pick = 0
local pad_presses = 0
_PAD_SENT = {}
game.event.gamepad = function(gtype, joystick, button)
  table.insert(_PAD_SENT, gtype:sub(1, 1) .. ':' .. button)
  pad_presses = pad_presses + 1
  if button == 'x' and G.stepstone_options and G.stepstone_options[2] then game_stone_pick = game_stone_pick + 1 end
  if button == 'a' then game.event.mouse('pressed', 0, 0, 1) end   -- the game fakes a click for A
end
game.ui.getTooltip = function()
  _TT_EXP = G.settings.a11y.expand_tooltips
  _TT_AXIS = G.joystick and G.joystick:getGamepadAxis('triggerright')
end
local Q = loadMod('' .. MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')
Q.step(0.01)
local function clearAll() for i = 1, 30 do S[i]:call('clear') end end
local function pickup(item, count, stats)
  local src = { props = { item = item, count = count, stats = stats or {} } }
  return game.ui.addSlot(src, pmenu, { 1, 30 }, true)
end

-- a new item goes to the inventory, not the hotbar
clearAll()
pickup('log', 5)
assert(S[11].props.item == 'log' and S[11].props.count == 5 and S[2].props.item == '', 'pickup went to the hotbar')
-- a hotbar stack with room is still topped up first
clearAll()
S[3]:call('set', 'reeds', 4)
pickup('reeds', 6)
assert(S[3].props.count == 10 and S[11].props.item == '', 'hotbar stack not topped up')
-- an inventory stack is topped up too
clearAll()
S[15]:call('set', 'log', 2)
pickup('log', 3)
assert(S[15].props.count == 5 and S[11].props.item == '', 'inventory stack not topped up')
-- a tool (count 0) goes to the inventory
clearAll()
local c, added = pickup('axe1', 0, { hp = 50, mhp = 100 })
assert(added and S[11].props.item == 'axe1' and S[11].props.stats.hp == 50, 'tool not put in the inventory')
-- full inventory: the hotbar takes it
clearAll()
for i = 11, 30 do S[i]:call('set', 'axe1', 0, { hp = 1 }) end
pickup('log', 7)
assert(S[2].props.item == 'log' and S[2].props.count == 7, 'full inventory: hotbar not used')
-- a shift-click (not fake, no range): the source slot is cleared
clearAll()
local chest = slot(1); chest.props.type = ''
chest:call('set', 'log', 9)
game.ui.addSlot(chest, pmenu)
assert(S[11].props.count == 9 and chest.props.item == '', 'shift-click: not moved / source not cleared')
-- the hotbar toggle (range 1-10 or 11-30) is left to the game
clearAll()
local hs = slot(12); hs:call('set', 'log', 3)
game.ui.addSlot(hs, pmenu, { 1, 10 })
assert(S[2].props.item == 'log', 'hotbar toggle changed')
-- other menus are untouched
local other = { slots = { slot(2), slot(3) } }
local o = { props = { item = 'log', count = 1, stats = {} } }
game.ui.addSlot(o, other, nil, true)
assert(other.slots[1].props.item == 'log', 'other menu changed')
-- setting off: the game's order
G.mudcow.settings.MudcowCore.cfg.inv_first = false
clearAll(); pickup('log', 1)
assert(S[2].props.item == 'log', 'setting off still fills the inventory first')
G.mudcow.settings.MudcowCore.cfg.inv_first = true
print('inventory first ok')

-- auto refill: a stack runs out, the same item comes in from the inventory
clearAll()
S[4]:call('set', 'log', 1)
S[20]:call('set', 'log', 30)
S[4]:call('decr')
assert(S[4].props.item == 'log' and S[4].props.count == 30 and S[20].props.item == '', 'stack not refilled')
-- a tool breaks: the most worn spare comes in, a different tool never does
clearAll()
S[5]:call('set', 'axe1', 0, { hp = 1, mhp = 100 })
S[12]:call('set', 'axe1', 0, { hp = 80, mhp = 100 })
S[13]:call('set', 'axe1', 0, { hp = 20, mhp = 100 })
S[14]:call('set', 'axe2', 0, { hp = 5, mhp = 100 })
S[5]:call('use')
assert(S[5].props.item == 'axe1' and S[5].props.stats.hp == 20 and S[13].props.item == '' and S[12].props.item == 'axe1', 'most worn tool not swapped in')
-- not empty yet: nothing moves
S[5]:call('use')
assert(S[5].props.stats.hp == 19 and S[12].props.item == 'axe1', 'refilled a slot that was not empty')
-- nothing to refill from
clearAll()
S[6]:call('set', 'reeds', 1)
S[6]:call('decr')
assert(S[6].props.item == '', 'refilled from nothing')
-- setting off
G.mudcow.settings.MudcowCore.cfg.auto_refill = false
S[6]:call('set', 'log', 1); S[20]:call('set', 'log', 5)
S[6]:call('decr')
assert(S[6].props.item == '' and S[20].props.count == 5, 'refilled with the setting off')
G.mudcow.settings.MudcowCore.cfg.auto_refill = true
print('auto refill ok')

-- Quickstack has its own key: Q (Set Target Menu) no longer quick-stores, Z does;
-- only with nothing hovered; the HUD button (outside a key press) still works
G.game_state = 'GAME'; G.paused = false
G.player.x, G.player.y = 100, 100
tn.util.withObjs = function(fn) fn({ oid = 'crate1', x = 110, y = 100, props = {} }) end
tn.util.distance = function(x1, y1, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) end
G.highlighted_menu, G.highlighted_ui = nil, nil
game.event.key('q')
assert(stored == 0, 'Set Target Menu still quick-stored: ' .. stored)
game.event.key('z')
assert(stored == 1, 'Quickstack key did not quick-store: ' .. stored)
G.highlighted_menu = {}
game.event.key('z')
assert(stored == 1, 'quick-stored with a menu under the mouse')
G.highlighted_menu = nil
game.ui.quickStore({ oid = 'crate1' })
assert(stored == 2, 'HUD quick-stack button blocked')
print('quickstack ok')

-- input mode follows the last real press: a gamepad button -> gamepad mode with
-- that controller; a key or mouse button -> keyboard mode (the controller hidden
-- from the game's check); the A button's fake click doesn't count
local pad = { getGUID = function() return 'PAD1' end }
game.gamepad.findJoysticks()
assert(seen_joystick == nil and G.settings.joystick == 'OLD', 'keyboard mode at start')
game.event.gamepad('pressed', pad, 'a')
assert(seen_joystick == 'PAD1', 'gamepad button did not switch to gamepad mode')
game.gamepad.findJoysticks()
assert(seen_joystick == 'PAD1', 'fake click from A switched back to keyboard')
game.event.gamepad('released', pad, 'a')
game.event.key('w')
assert(seen_joystick == nil, 'key press did not switch to keyboard mode')
game.event.gamepad('pressed', pad, 'b')
assert(seen_joystick == 'PAD1', 'second gamepad press')
game.event.mouse('pressed', 0, 0, 1)
assert(seen_joystick == nil, 'mouse button did not switch to keyboard mode')
game.event.mouse('released', 0, 0, 1)
assert(G.settings.joystick == 'PAD1', 'chosen controller not kept')
print('input switching ok')

-- on a lily pad the d-pad picks the stone in that direction; X no longer does;
-- the stones' prompts are drawn by Core (the game's own prompt is skipped)
G.camera = { draw_x = 0, draw_y = 0 }
G.gamepad = true
G.player.props.onpad = true
G.player.props.hopping_target = stone(100, 100)
game.collision.setStepstones()
game.event.gamepad('pressed', pad, 'dpup')
assert(hopped_to == stone_up, 'd-pad up did not hop to the stone above')
game.event.gamepad('released', pad, 'dpup')
hopped_to = nil
game.event.gamepad('pressed', pad, 'dpright')
assert(hopped_to == stone_right, 'd-pad right did not hop to the stone on the right')
game.event.gamepad('released', pad, 'dpright')
game.event.gamepad('pressed', pad, 'x')
assert(game_stone_pick == 0, 'X still picked a stone')
assert(G.stepstone_options[1] == stone_right, 'stone options not put back')
game.event.gamepad('released', pad, 'x')
_STONE_PROMPTS = 0
local drawn = {}
local os2 = tn.draw.sprite
tn.draw.sprite = function(id) drawn[id] = true end
stone_up.scripts.draw(stone_up)
tn.draw.sprite = os2
assert(_STONE_PROMPTS == 0 and drawn['sp_mudcow_gp_dpup'], 'stone prompt not the d-pad arrow')
-- on a pad the gamepad targets the usual things (a bug for the net), not stones
local bug = { oid = 'critter3', props = {} }
G.stepstones = { stone_up, stone_right }
stone_up.oid, stone_right.oid = 'stepstone1', 'stepstone1'
_TARGETS = { stone_up, bug }
game.gamepad.setHighlighted()
assert(G.highlighted_obj == bug, 'on a pad the gamepad still only targets stones')
assert(G.player.props.onpad == true and not stone_up.disabled, 'pad state not put back')
local cp = { oid = 'centralpad', props = {} }
_TARGETS = { cp, bug }
local pick0 = game.gamepad.setHighlighted
G.player.props.onpad = true
-- the central pad keeps priority (the game picks it even on a pad)
G.highlighted_obj = nil
G.player.props.onpad = nil; G.gamepad = false
print('lily pad stones ok')

-- gamepad binds (step 5a): a press runs the actions bound to its button in
-- the keyboard's priority; Core's run in Core, the rest hand the game one of
-- its own buttons (A in the world, Start, Back)
G.game_state = 'GAME'; G.paused = false; G.book = nil
G.highlighted_menu, G.highlighted_ui = nil, nil
G.player.props.open = false; G.player.props.onpad = nil
G.stepstone_options = {}
tn.util.withObjs = function(fn) end
local eats = 0
G.player.props.nom = false; G.player.props.can_nom = true
local pcall0 = G.player.call
G.player.call = function(self, n, ...) if n == 'eat' then eats = eats + 1 return end return pcall0(self, n, ...) end
local function sent(fn) _PAD_SENT = {}; fn(); return table.concat(_PAD_SENT, ',') end
local function tap(b) local r = sent(function() game.event.gamepad('pressed', pad, b) end); game.event.gamepad('released', pad, b) return r end
Q.hop.state = nil   -- (a B press left from above)
-- X out in the world: Tongue (Core eats on release: a tap), the game gets nothing
assert(tap('x') == '' and eats == 0, 'X ate on its press')
Q.step(0.01)
assert(eats == 1, 'X did not eat in Core')
-- A: Interact, the game's A; Start: the game's Inventory
assert(tap('a') == 'p:a', 'A not Interact')
assert(tap('start') == 'p:start', 'Start not Inventory')
-- Y: Quickstack (Core); the game gets nothing
assert(tap('y') == '', 'Y handed on')
-- LB / RB: Hotbar Left / Right (Core)
G.player.props.highlighted = 1
assert(tap('leftshoulder') == '' and G.player.props.highlighted == 10, 'LB not Hotbar Left')
tap('rightshoulder')
assert(G.player.props.highlighted == 1, 'RB not Hotbar Right')
-- Tongue moved to Y: X does nothing; Y eats first (gameplay order: Tongue is before Quickstack)
Q.setPadBind('eat', 'y')
assert(tap('x') == '' and eats == 1, 'X still ate')
assert(tap('y') == '')
Q.step(0.01)
assert(eats == 2, 'Y did not eat')
Q.setPadBind('eat', nil)
-- the inventory open: the d-pad navigates (the game's), B doesn't close it
-- (a view toggle), A on nothing is the game's
G.player.props.open = true
assert(tap('dpup') == 'p:dpup', 'd-pad not navigation in the inventory')
assert(tap('b') == '', 'B closed the inventory')
assert(tap('a') == 'p:a', 'A not the game own in a window')
G.player.props.open = false
-- Interact moved to RB: A does nothing; RB interacts (before Hotbar Right)
Q.setPadBind('interact', 'rightshoulder')
assert(tap('a') == '', 'A still interacts after moving Interact')
G.player.props.highlighted = 1
assert(tap('rightshoulder') == 'p:a' and G.player.props.highlighted == 1, 'RB not Interact alone')
-- paused: the game's own buttons (its menus)
G.paused = true
assert(tap('a') == 'p:a', 'A not the game own while paused')
G.paused = false
-- a lost release (eaten somewhere): the next press lets go of the old one first
game.event.gamepad('pressed', pad, 'rightshoulder')
assert(sent(function() game.event.gamepad('pressed', pad, 'rightshoulder') end) == 'r:a,p:a', 'lost release not healed: ' .. table.concat(_PAD_SENT, ','))
game.event.gamepad('released', pad, 'rightshoulder')
-- binds are saved in ACT's file
assert(H.store['mudcow_binds.json'].interact.pad == 'rightshoulder', 'binds not saved')
Q.setPadBind('interact', nil)
assert(H.store['mudcow_binds.json'].interact == nil, 'default not cleared')
G.player.call = pcall0
print('gamepad binds ok')

-- her glyphs: a column of face buttons per controller type, PlayStation
-- shoulders as L1/R1, Switch + / -, the rest Xbox-style; stick click = pressed stick
local function gl(t, b) G.gamepad_type = t; return (Q.padGlyph(b)) end
assert(gl(1, 'a') == 'sp_mudcow_gp_a1' and gl(2, 'a') == 'sp_mudcow_gp_a2' and gl(4, 'y') == 'sp_mudcow_gp_y4', 'face glyphs')
assert(gl(3, 'leftshoulder') == 'sp_mudcow_gp_lb_ps' and gl(2, 'leftshoulder') == 'sp_mudcow_gp_lb_xb', 'shoulder glyphs')
assert(gl(2, 'start') == 'sp_mudcow_gp_plus' and gl(4, 'back') == 'sp_mudcow_gp_view' and gl(3, 'start') == 'sp_mudcow_gp_menu', 'start / back glyphs')
assert(gl(1, 'rightstick') == 'sp_mudcow_gp_rpress' and gl(1, 'lstick') == 'sp_mudcow_gp_ltilt' and gl(1, 'dpleft') == 'sp_mudcow_gp_dpleft', 'stick / d-pad glyphs')
assert(select(2, Q.padGlyph('triggerleft')) == 32, 'triggers are 32 wide')
assert(tn.internals.sprites['sp_mudcow_gp_a1'] and tn.internals.sprites['sp_mudcow_gp_a1_hover'], 'glyph sprites not made')
G.gamepad_type = nil
print('glyphs ok')

-- binding: hold B backs out, a tap of B binds B; triggers hand on once per pull;
-- Expand Tooltips is a job (LT): the game no longer sees the triggers there
local now = 100
love.timer.getTime = function() return now end
Q.padWait('eat')
game.event.gamepad('pressed', pad, 'b')
now = now + 0.6
Q.step(0.01)
game.event.gamepad('released', pad, 'b')
assert(Q.padBindOf('eat') == 'x', 'holding B did not back out of the bind')
Q.padWait('eat')
game.event.gamepad('pressed', pad, 'b')
game.event.gamepad('released', pad, 'b')
assert(Q.padBindOf('eat') == 'b', 'a tap of B did not bind B')
Q.padWait('eat')
game.event.gamepad('pressed', pad, 'triggerright')
game.event.gamepad('pressed', pad, 'triggerright')   -- still pulled: ignored
game.event.gamepad('released', pad, 'triggerright')
assert(Q.padBindOf('eat') == 'triggerright', 'trigger not bindable')
Q.setPadBind('eat', nil)
Q.setPadBind('interact', 'triggerright')
G.game_state = 'GAME'; G.paused = false; G.highlighted_ui = nil; G.highlighted_menu = nil
_PAD_SENT = {}
game.event.gamepad('pressed', pad, 'triggerright')
game.event.gamepad('pressed', pad, 'triggerright')
assert(table.concat(_PAD_SENT, ',') == 'p:a', 'trigger handed on more than once: ' .. table.concat(_PAD_SENT, ','))
game.event.gamepad('released', pad, 'triggerright')
Q.setPadBind('interact', nil)
-- Expand Tooltips: LT pulled -> expanded; the game reads 0 from the triggers
G.settings.a11y.expand_tooltips = false
G.gamepad = true
G.joystick = { getGamepadAxis = function(self, a) return (a == 'triggerleft' or a == 'triggerright') and 1 or 0 end,
  isGamepadDown = function(self, b) return false end }
game.ui.getTooltip()
assert(_TT_EXP == true and _TT_AXIS == 0, 'LT did not expand / triggers still seen by the game')
assert(G.settings.a11y.expand_tooltips == false and G.joystick.getGamepadAxis, 'tooltip state not put back')
Q.setPadBind('tooltips', 'y')
game.ui.getTooltip()
assert(_TT_EXP == false, 'expanded with the triggers after moving Expand Tooltips to Y')
Q.setPadBind('tooltips', nil)
G.gamepad = false; G.joystick = nil
print('rebind mode ok')

-- right stick: placing swings the spot around the frog (one tile, stays where
-- aimed); otherwise it targets the nearest thing in that direction; the game's
-- LT / RT nudge doesn't see the triggers, but trigger presses still arrive
local stick = { rightx = 0, righty = 0, triggerleft = 0, triggerright = 0 }
G.joystick = { getGamepadAxis = function(self, a) return stick[a] or 0 end, isGamepadDown = function() return false end,
  getGUID = function() return 'PAD1' end }
G.gamepad = true; G.game_state = 'GAME'; G.paused = false; G.book = nil
G.highlighted_menu, G.highlighted_ui = nil, nil
G.player.x, G.player.y, G.player.scale_x, G.player.layer = 100, 100, 1, 0
G.player.props.onpad = nil; G.player.props.open = false
local EQ = 'lamp'
G.player.call = function(self, n) if n == 'equipped' then return { props = { item = EQ } } end end
G.dictionary.lamp = { oid = 'lamp', placeable = 'lamp' }
G.camera = { draw_x = 0, draw_y = 0 }
_TARGETS = {}
local objs = {}
tn.util.withObjs = function(fn) for _, o in ipairs(objs) do fn(o) end end
-- placing, not aimed yet: in front (facing right)
stick.triggerleft = 1
game.gamepad.setHighlighted()
assert(_NUDGE_SEEN == 0, 'the game still sees LT for its nudge')
stick.triggerleft = 0
game.gamepad.setHighlighted()
-- a job on a trigger still fires (Core sends the trigger presses itself)
Q.setPadBind('interact', 'triggerright')
stick.triggerright = 1
_PAD_SENT = {}
game.gamepad.setHighlighted()
assert(table.concat(_PAD_SENT, ','):find('p:a'), 'Interact on RT did not fire: ' .. table.concat(_PAD_SENT, ','))
-- held: the game's own (wrong) release from inside setHighlighted is ignored,
-- so Eat fires once, not every step
_PAD_SENT = {}
game.gamepad.setHighlighted(); game.gamepad.setHighlighted()
assert(not table.concat(_PAD_SENT, ','):find('p:a'), 'held trigger fired again: ' .. table.concat(_PAD_SENT, ','))
stick.triggerright = 0
game.gamepad.setHighlighted()
Q.setPadBind('interact', nil)
assert(G.mouse.x == 100 + 8 + 16 and G.mouse.y == 100 + 16, 'placement not one tile in front: ' .. G.mouse.x .. ',' .. G.mouse.y)
-- aim up, let go: stays up
stick.righty = -1
game.gamepad.setHighlighted()
stick.righty = 0
game.gamepad.setHighlighted()
assert(G.mouse.x == 108 and G.mouse.y == 100, 'placement aim did not stay up: ' .. G.mouse.x .. ',' .. G.mouse.y)
-- targeting: a tree to the right, a rock (nearer) to the left
EQ = 'axe1'
local tree = { oid = 'tree1', x = 130, y = 100, layer = 0, visible = true, bbox = { l = 0, t = 0, w = 16, h = 16 }, props = {} }
local rock = { oid = 'rock1', x = 80, y = 100, layer = 0, visible = true, bbox = { l = 0, t = 0, w = 16, h = 16 }, props = {} }
objs = { tree, rock }
_TARGETS = { rock }
stick.rightx = 1
game.gamepad.setHighlighted()
assert(G.highlighted_obj == tree, 'right stick did not target the thing to the right')
stick.rightx = 0
game.gamepad.setHighlighted()
assert(G.highlighted_obj == tree, 'the target direction was not remembered after letting go')
objs = { rock }   -- nothing that way: the game's own pick
game.gamepad.setHighlighted()
assert(G.highlighted_obj == rock, 'nothing in the direction: no fallback to the automatic target')
G.gamepad = false; G.joystick = nil
print('right stick ok')

-- holding Interact keeps swinging: the game's re-press reaches the game, and
-- "is A down" reads the button Interact is bound to
do
  local down = {}
  G.joystick = { getGamepadAxis = function() return 0 end, isGamepadDown = function(self, b) return down[b] == true end,
    getGUID = function() return 'PAD1' end }
  G.gamepad = true; G.game_state = 'GAME'; G.paused = false; G.highlighted_ui = nil; G.highlighted_menu = nil
  G.player.props.open = false
  _HOLD_A = true
  down.a = true
  game.event.gamepad('pressed', G.joystick, 'a')
  _PAD_SENT = {}
  game.gamepad.setHighlighted()
  assert(table.concat(_PAD_SENT, ','):find('p:a'), 'held A not re-pressed: ' .. table.concat(_PAD_SENT, ','))
  down.a = nil
  game.event.gamepad('released', G.joystick, 'a')
  -- Interact on RB: holding RB re-presses A; holding the real A does nothing
  Q.setPadBind('interact', 'rightshoulder')
  down.rightshoulder = true
  game.event.gamepad('pressed', G.joystick, 'rightshoulder')
  _PAD_SENT = {}
  game.gamepad.setHighlighted()
  assert(table.concat(_PAD_SENT, ','):find('p:a'), 'held RB (Interact) not re-pressed as A')
  down.rightshoulder = nil
  game.event.gamepad('released', G.joystick, 'rightshoulder')
  _PAD_SENT = {}
  game.gamepad.setHighlighted()
  assert(not table.concat(_PAD_SENT, ','):find('p:a'), 'A re-pressed after RB was let go')
  Q.setPadBind('interact', nil)
  _HOLD_A = nil
  G.gamepad = false; G.joystick = nil
end
print('hold interact ok')

-- Snap/Transfer on a trigger: the game's held('SHIFT') reads the axis (it crashed
-- asking isGamepadDown for a trigger)
G.joystick = { getGamepadAxis = function(self, a) return a == 'triggerright' and 1 or 0 end,
  isGamepadDown = function(self, b) error('Invalid gamepad button: ' .. b) end }
G.input.mode = 2
Q.setPadBind('snap', 'triggerright')
assert(G.input:held('SHIFT') == true, 'snap on RT not held')
Q.setPadBind('snap', nil)
assert(G.input:held('SHIFT') == false, 'snap on LT held while RT pulled')
G.input.mode = 1
G.joystick = nil
print('snap on trigger ok')
