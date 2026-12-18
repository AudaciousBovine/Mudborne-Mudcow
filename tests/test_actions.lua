-- ACT: the action table and its binds file (step 1 of the controls rewrite)
local G = game.g
game.world.resetGame = function() end; game.world.saveSettings = function() end
game.ui.getTooltip = function() end
game.gamepad = { findJoysticks = function() end }
game.event.gamepad = function() end
game.world.pauseGame = function() end
-- (the game's own defaults: Core's binds replace them)
G.input = setmetatable({ config = { INVENTORY = { 'e', 'start' }, TARGET = { 'q', '' }, SHIFT = { 'lshift', 'leftshoulder' },
  ESCAPE = { 'tab', 'b' }, RESPAWN = { 'r', '' }, BOOK1 = { 'g', 'dpup' }, BOOK2 = { 'f', 'dpleft' }, BOOK3 = { 'n', 'dpdown' },
  BOOK4 = { 'm', 'dpright' }, TRASH = { 'delete', '' }, SPACE = { 'space', '' }, UP = { 'w', 'leftyu' } }, mode = 1 }, tn.class.input)
G.audio = { call = function() end }
G.mods = {}
G.mouse = { x = 0, y = 0, props = {}, call = function() end }
local store = _H.store
-- old files are not read (reset to the new defaults)
store['dual_binds.json'] = { BACK_MAIN = 'x' }
-- (for the dispatcher below) the game's key handler logs what reaches it
local keylog, heldlog = {}, {}
game.event.key = function(k)
  table.insert(keylog, k)
  heldlog = {}
  for _, a in ipairs({ 'INVENTORY', 'SPACE', 'TRASH', 'TARGET', 'UP' }) do heldlog[a] = G.input:held(a) end
end
local mouselog = {}
game.event.mouse = function(t, x, y, b) table.insert(mouselog, t .. b) end
local scrolls = 0
game.event.scroll = function(px, py) scrolls = scrolls + 1; G.player.props.highlighted = 5 end
local books = {}
game.ui.openBooks = function(oid, key) table.insert(books, oid or ('key:' .. tostring(key))) end
local target = nil
game.ui.setTarget = function(m) target = m end
local find_calls = 0
game.ui.findUI = function(menu, dir) find_calls = find_calls + 1; return nil end   -- (the bottom row: nothing below)
G.player = _H.mkobj('player', 100, 100, { bbox = { l = 0, t = 0, w = 16, h = 16 } })
G.player.props.nom = false; G.player.props.can_nom = true
local eats = 0
G.player.scripts.eat = function() eats = eats + 1 end
G.player.scripts.equipped = function() return { props = { item = '' } } end
tn.util.distance = tn.util.distance or function(x1, y1, x2, y2) return math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) end
local qs = 0
game.ui.quickStore = function() qs = qs + 1 end
_H.mkobj('crate1', 120, 100, { bbox = { l = 0, t = 0, w = 16, h = 16 } })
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


-- step 2: the dispatcher. Core's actions on a key in priority order; the
-- first that acts takes the press, otherwise it goes on to the game
G.game_state = 'GAME'; G.paused = false
Q.step(0.01)
local function press(k) keylog = {}; game.event.key(k, k, false) end
-- Q out in the world: Menu Back can't act, Quickstack does and takes the key
press('q')
assert(qs == 1 and #keylog == 0, 'Q in the world did not quickstack (or leaked): ' .. qs .. ' ' .. #keylog)
-- F eats (Tongue), and the key stops there
press('f')
Q.step(0.01)   -- (a tap: it eats on release)
assert(eats == 1 and #keylog == 0, 'F did not eat')
-- over a menu: Quickstack can't act (gameplay, nothing may be hovered), so Q
-- goes on to the game (its Set Target Menu)
G.highlighted_menu = {}
press('q')
assert(qs == 1 and keylog[1] == 'q', 'Q over a menu did not go on to the game')
G.highlighted_menu = nil
-- a window open (a chest): Menu Back (Q) closes it (the game's Close
-- Menu/s), and Quickstack doesn't run
local chest = _H.mkobj('crate2', 300, 300, { bbox = { l = 0, t = 0, w = 16, h = 16 } })
chest.class, chest.menu = 'MENUOBJ', { is_open = true }
press('q')
assert(keylog[1] == 'escape' and #keylog == 1 and qs == 1, 'Back did not close the open window: ' .. tostring(keylog[1]))
chest.menu.is_open = false
-- the inventory alone is a view toggle, not a menu (her call): Back leaves it
-- open; Q goes on to Quickstack's rule (nothing hovered: it quickstacks)
G.player.props.open = true
press('q')
assert(#keylog == 0 and qs == 2, 'Back acted on the inventory')
G.player.props.open = false
-- a key no action has goes on
press('k')
assert(keylog[1] == 'k', 'unbound key swallowed')
-- F1: Photo Mode
press('f1')
assert(G.dev_photo_mode == true and #keylog == 0, 'F1 did not toggle photo mode')
press('f1')
print('dispatcher ok')

-- step 3: the game's actions run from Core. The game's input table follows
-- ACT (her defaults replace the game's), Escape is locked
Q.step(0.01)
local cfg = G.input.config
assert(cfg.INVENTORY[1] == 'b' and cfg.BOOK2[1] == 'n' and cfg.SPACE[1] == 'r' and cfg.RESPAWN[1] == 'z'
  and cfg.TARGET[1] == 't' and cfg.ESCAPE[1] == 'escape', 'game input table not synced: ' .. cfg.INVENTORY[1])
-- B: the game's Inventory, handed on alone (only INVENTORY held for the call)
local opened = 0
G.player.scripts.openInventory = function() opened = opened + 1 end
press('b')
assert(keylog[1] == 'mudcow_action' and heldlog.INVENTORY and not heldlog.UP, 'B did not run Inventory alone')
-- E (the game's old Inventory key) is Interact / Proceed only now: nothing to
-- act on, so it goes on to the game with none of Core's actions held
press('e')
assert(keylog[1] == 'e' and not heldlog.INVENTORY, 'E still the game inventory')
-- R: Ribbit (the game's SPACE); Space no longer ribbits (Hop, step 7)
press('r'); Q.step(0.01)   -- (a tap: it croaks on release)
assert(keylog[1] == 'mudcow_action' and heldlog.SPACE, 'R did not ribbit')
press('space')
assert(keylog[1] == nil, 'Space still goes to the game (it is Hop now)')
Q.step(0.01)   -- (Space let go: a hop in place)
-- books: G N J M open books 1-4 by name; the game's own key check never does
books = {}
press('g'); press('n'); press('j'); press('m')
assert(table.concat(books, ',') == 'book1,book2,book3,book4', 'books: ' .. table.concat(books, ','))
books = {}
press('f')     -- (Tongue now; F was the game's book 2)
assert(#books == 0 or books[1] ~= 'book2', 'F opened book 2')
-- T over a window: Set Target Menu; not over one: nothing
local win = {}
G.highlighted_menu = win
press('t')
assert(target == win and #keylog == 0, 'T did not set the target')
G.highlighted_menu = nil
target = nil
press('t')
assert(target == nil and keylog[1] == 't', 'T acted with nothing hovered')
-- Delete over an inventory slot: Trash
G.player.menu = { is_open = true }
G.highlighted_ui = { type = 'slot' }
press('delete')
assert(heldlog.TRASH, 'Delete did not trash')
G.highlighted_ui = nil
-- held Respawn (Z) reads as the game's RESPAWN; SHIFT is Snap's key
local down = {}
local isdown = love.keyboard.isDown
love.keyboard.isDown = function(k) return down[k] == true end
down.z = true
assert(G.input:held('RESPAWN') and not G.input:held('INVENTORY'), 'Z not held as Respawn')
down.z = nil; down.lshift = true
assert(G.input:held('SHIFT'), 'Shift not held as Snap')
down.lshift = nil
love.keyboard.isDown = isdown
-- an edit in the game's own Keybinds buttons goes into ACT
cfg.INVENTORY[1] = 'i'
Q.step(0.01)
assert(A.keys('inventory') == 'i' and cfg.INVENTORY[1] == 'i', 'game button edit not in ACT')
A.reset('inventory')
Q.step(0.01)
assert(cfg.INVENTORY[1] == 'b', 'ACT reset not in the game table')
print('game actions ok')

-- step 4: the interface actions on slots
tn.util.copy = tn.util.copy or function(t) return t end
local clicks = {}
local function mkslot(item, count)
  local u = { type = 'slot', props = { item = item, count = count, stats = {} }, scripts = {} }
  u.scripts.click = function(self, btn) table.insert(clicks, { btn = btn, shift = G.input:held('SHIFT'), pocket = G.dictionary.backpack1 and G.dictionary.backpack1.pocket }) end
  u.scripts.set = function(self, it, n) self.props.item, self.props.count = it, n end
  u.scripts.incr = function(self, n) self.props.count = self.props.count + n end
  u.call = function(self, name, ...) return self.scripts[name](self, ...) end
  return u
end
G.dictionary.backpack1 = { pocket = true, singular = true }
G.dictionary.log = {}
local bindex = nil
game.ui.openBindex = function(u) bindex = u end
local function click(u, btn) clicks = {}; mouselog = {}; tn.highlighted.ui = u; G.highlighted_ui = u; game.event.mouse('pressed', 0, 0, btn) end
-- right click on a stack: Pick Up Half (the game's right click), never seen by the game's mouse code
local logs = mkslot('log', 10)
click(logs, 2)
assert(clicks[1] and clicks[1].btn == 2 and #mouselog == 0 and tn.highlighted.ui == nil, 'right click not Pick Up Half')
-- right click on a backpack: picked up like any item (the game opened it)
local bag = mkslot('backpack1', 1)
click(bag, 2)
assert(clicks[1] and clicks[1].btn == 2 and clicks[1].pocket == nil and G.dictionary.backpack1.pocket == true, 'backpack not picked up')
-- middle click on a backpack: Use Inventory Item (opens it)
click(bag, 3)
assert(bindex == bag and #clicks == 0, 'middle click did not open the backpack')
-- middle click on an empty slot: Sort; on a plain item: nothing (Gather is unbound)
local empty = mkslot('', 0)
click(empty, 3)
assert(clicks[1] and clicks[1].btn == 3, 'middle click did not sort')
click(logs, 3)
assert(#clicks == 0 and #mouselog == 0, 'middle click gathered (Gather is unbound)')
-- Gather bound to G... (G is Book 1, a gameplay action: over a slot Gather comes first)
A.setKey('gather', 1, 'g')
books = {}; clicks = {}
press('g')
assert(clicks[1] and clicks[1].btn == 3 and #books == 0, 'Gather on G over a slot')
A.setKey('gather', 1, nil)
-- left click: the game's own (passes on)
click(logs, 1)
assert(#clicks == 0 and mouselog[1] == 'pressed1' and tn.highlighted.ui == logs, 'left click on a slot not the game own')
-- Ctrl + left click: Quick Move All But One (the move as a quick move, one stays)
local down = {}
local isdown = love.keyboard.isDown
love.keyboard.isDown = function(k) return down[k] == true end
down.lctrl = true
click(logs, 1)
assert(clicks[1] and clicks[1].shift and logs.props.count == 10, 'Ctrl click not all but one: ' .. tostring(logs.props.count))
down.lctrl = nil
-- SHIFT: Quick Move's key over a slot, Snap's elsewhere, Expand Tooltips' in a tooltip
A.setKey('snap', 1, 'k')
down.lshift = true
assert(G.input:held('SHIFT'), 'Shift over a slot not Quick Move')
G.highlighted_ui = nil
assert(not G.input:held('SHIFT'), 'Shift still Snap after Snap moved to K')
down.k = true
assert(G.input:held('SHIFT'), 'K not Snap')
A.setKey('snap', 1, nil); down.k = nil
love.keyboard.isDown = isdown
-- hotbar keys; the wheel moves the hotbar only while it is bound
G.player.props.highlighted = 10
A.setKey('hotbarr', 1, 'p')
press('p')
assert(G.player.props.highlighted == 1, 'hotbar right key did not wrap')
G.player.props.highlighted = 2
A.setKey('hotbarl', 1, '')
game.event.scroll(0, 1)
assert(G.player.props.highlighted == 2 and scrolls == 1, 'the wheel moved the hotbar while unbound')
A.setKey('hotbarr', 1, nil); A.setKey('hotbarl', 1, nil)
game.event.scroll(0, 1)
assert(G.player.props.highlighted == 5, 'the wheel did not move the hotbar')
print('interface actions ok')

-- step 5b: Swap Gamepad Sticks, the book bar on a gamepad
local core = G.mudcow.settings.MudcowCore
local axes = { leftx = 0.1, rightx = 0.9, triggerright = 0 }
local JM = { __index = { getGamepadAxis = function(self, a) return axes[a] or 0 end,
  isGamepadDown = function(self, b) return self.down[b] == true end, getGUID = function() return 'P' end } }
local joy = setmetatable({ down = {} }, JM)
G.joystick = joy; G.gamepad = true; G.input.mode = 2
G.highlighted_ui, G.highlighted_menu = nil, nil
Q.step(0.01)
assert(joy:getGamepadAxis('leftx') == 0.1, 'sticks swapped while off')
core.cfg.swap_sticks = true
assert(joy:getGamepadAxis('leftx') == 0.9 and joy:getGamepadAxis('rightx') == 0.1, 'sticks not swapped')
core.cfg.swap_sticks = false
-- the book bar: hold RT, the d-pad moves along it, A opens a book
local lib = { is_open = true, ui = {} }
local opened_book = nil
local function bookUi(n, x)
  local u = { type = 'book' .. n, x = x, y = 200, visible = true, scripts = {} }
  u.getMenu = function() return lib end
  u.scripts.click = function() opened_book = n end
  table.insert(lib.ui, 1, u)
  return u
end
local b1, b2, b3, b4 = bookUi(1, 10), bookUi(2, 27), bookUi(3, 44), bookUi(4, 61)
G.player.library = lib
local function ptap(b) game.event.gamepad('pressed', joy, b); game.event.gamepad('released', joy, b) end
axes.triggerright = 1
game.event.gamepad('pressed', joy, 'triggerright')
assert(G.highlighted_ui == b1, 'Focus Book Bar did not highlight the first book')
ptap('dpright')
assert(G.highlighted_ui == b2, 'd-pad did not move along the bar')
ptap('dpleft'); ptap('dpleft')
assert(G.highlighted_ui == b4, 'the bar does not wrap')
books = {}
ptap('a')
assert(opened_book == 4 and #books == 0, 'A did not open the focused book')
axes.triggerright = 0
game.event.gamepad('released', joy, 'triggerright')
Q.step(0.01)
assert(G.highlighted_ui == nil, 'letting go of Focus Book Bar kept the highlight')
-- Gamepad Book Navigation: Shortcut (the d-pad opens books), Book Bar (it doesn't)
books = {}
ptap('dpup')
assert(books[1] == 'book1', 'Shortcut: d-pad did not open book 1')
core.cfg.pad_books = 'bookbar'
books = {}
ptap('dpup')
assert(#books == 0, 'Book Bar: the d-pad still opened a book')
core.cfg.pad_books = 'shortcut'
-- the inventory open: down from the bottom row reaches the bar, along it, up leaves it
G.player.props.open = true
G.player.menu = { is_open = true }
local slotu = { type = 'slot', x = 30, y = 100, getMenu = function() return G.player.menu end }
G.highlighted_ui = slotu
assert(game.ui.findUI(G.player.menu, 'down') == b2, 'down from the inventory did not reach the nearest book')
G.highlighted_ui = b2
assert(game.ui.findUI(G.player.menu, 'right') == b3 and game.ui.findUI(G.player.menu, 'down') == nil, 'not along the bar')
local n0 = find_calls
game.ui.findUI(G.player.menu, 'up')
assert(find_calls == n0 + 1, 'up from the bar not the game own search')
G.player.props.open = false; G.highlighted_ui = nil
G.gamepad = false; G.input.mode = 1; G.joystick = nil
print('gamepad book bar ok')

----------------------------------------------------------------
-- Hop (step 7): tap / hold-to-aim, its cost, walls and deep water
do
  local T = 10
  local oget, oisdown = love.timer.getTime, love.keyboard.isDown
  love.timer.getTime = function() return T end
  local kdown = {}
  love.keyboard.isDown = function(k) return kdown[k] == true end
  G.game_state, G.paused, G.book, G.gamepad = 'GAME', false, nil, false
  G.camera = { draw_x = 0, draw_y = 0 }
  G.mouse.x, G.mouse.y = 0, 0
  G.highlighted_ui, G.highlighted_menu = nil, nil
  local P = G.player
  P.x, P.y, P.layer = 100, 100, 0
  P.bbox = { l = 2, t = 10, w = 12, h = 8 }
  P.props.floor_map = {}
  P.props.vx, P.props.vy = 0, 0
  P.props.ground = 'grass'
  -- a stand-in for the game's player step (Core's hop wraps it)
  P.scripts.step = function(self) end
  local H = Q.hop
  -- her defaults (2026-12-15)
  G.mudcow.hop, G.mudcow.croak, G.mudcow.tongue = nil, nil, nil
  local dh, dc, dt = H.cfg('hop'), H.cfg('croak'), H.cfg('tongue')
  assert(dh.cost == 10 and dh.charge_cost == 2 and H.maxCost(dh) == 14 and dh.distance == 32
    and dh.min_distance == 16 and dh.max_distance == 48 and dh.increase_rate == 8, 'hop defaults')
  assert(dc.cost == 5 and dc.charge_cost == 0 and dc.distance == 64 and dc.min_distance == 32
    and dc.max_distance == 80 and dc.increase_rate == 8, 'croak defaults')
  assert(dt.cost == 0 and H.maxCost(dt) == 0 and dt.distance == 16 and dt.min_distance == 16
    and dt.max_distance == 24 and dt.increase_rate == 8, 'tongue defaults')
  -- charging poses follow the ground, as the game's own
  do
    local f = { props = {} }
    local function gp(ground, floor, spr) f.props.ground, f.props.floor = ground, floor or ''; return H.groundPose(f, spr) end
    assert(gp('water', '', 'sp_player_ribbet') == 'sp_player_ribbet_water', 'croak in water')
    assert(gp('mud', '', 'sp_player_nom') == 'sp_player_nom_mud', 'tongue in mud')
    assert(gp('grass', 'floor2', 'sp_player_nom') == 'sp_player_nom_algae', 'tongue on algae')
    assert(gp('deep', '', 'sp_player_ribbet') == 'sp_player_ribbet', 'croak in deep')
    assert(gp('grass', '', 'sp_player_ribbet') == 'sp_player_ribbet', 'croak on grass')
    assert(gp('water', '', 'sp_player_crouch') == 'sp_player_crouch', 'crouch has no water pose')
  end
  -- the logic tests below use fixed values (the earlier defaults)
  G.mudcow.hop = { cost = 10, charge_cost = 0, distance = 48, min_distance = 16, max_distance = 48, increase_rate = 32 }
  G.mudcow.croak = { cost = 5, charge_cost = 0, distance = 64, min_distance = 32, max_distance = 64, increase_rate = 32 }
  G.mudcow.tongue = { cost = 5, charge_cost = 0, distance = 16, min_distance = 16, max_distance = 16, increase_rate = 32 }
  Q.step(0.01)
  H.flight = nil     -- (ends the hop left from the Space test above)
  P.props.hopping, P.props.curve, P.props.onpad, P.props.hp = false, nil, nil, 100
  local function fc() return H.flight and H.flight.curve end
  local function land() P.scripts.step(P, 1); P.x, P.y = 100, 100 end
  local function tap(vx, vy)
    P.props.vx, P.props.vy = vx or 0, vy or 0
    kdown.space = true; press('space'); T = T + 0.1; kdown.space = false
    Q.step(0.01)
  end
  local function hold(secs, mx, my)
    kdown.space = true; press('space')
    T = T + secs; Q.step(0.01); P.scripts.step(P, 0.01)
    G.mouse.x, G.mouse.y = mx, my
    kdown.space = false; Q.step(0.01)
  end
  -- tap while moving right: 3 tiles right, 10 hunger
  tap(1.4, 0)
  local c = fc()
  assert(c and c.pts[5] == 148 and c.pts[6] == 100 and P.props.hp == 90, 'tap hop')
  assert(P.props.hopping and P.props.onpad == nil and P.props.curve == nil, 'not Core\'s own hop')
  -- crouches first (the game's -0.5), then follows the curve
  P.scripts.step(P, 0.1)
  assert(P.sprite_id == 'sp_player_crouch' and P.x == 100, 'no crouch before take-off')
  P.scripts.step(P, 0.25)
  assert(P.sprite_id == 'sp_player_idle' and P.x > 100 and P.x < 148 and P.props.hopping, 'not in the air')
  -- no hop during a hop
  tap(1.4, 0)
  assert(fc() == c and keylog[1] == 'space', 'hopped during a hop')
  P.scripts.step(P, 1)
  assert(P.x == 148 and P.y == 100 and not P.props.hopping and H.flight == nil, 'landing')
  P.x, P.y = 100, 100
  -- moved by something else mid-hop (respawn): the hop ends there
  tap(1.4, 0)
  P.scripts.step(P, 0.3)
  P.x, P.y = 500, 500
  P.scripts.step(P, 0.1)
  assert(H.flight == nil and P.x == 500 and not P.props.hopping, 'respawn mid-hop')
  P.props.hp = 90
  P.x, P.y = 100, 100
  -- standing still: in place, free
  tap(0, 0)
  assert(fc().pts[5] == 100 and fc().pts[6] == 100 and P.props.hp == 90, 'in-place hop')
  land()
  -- held: the frog stops and crouches, then hops towards the mouse on release
  kdown.space = true; press('space'); T = T + 0.3; Q.step(0.01); P.scripts.step(P, 0.01)
  assert(P.props.hopping and P.sprite_id == 'sp_player_crouch', 'not crouching while aiming')
  G.mouse.x, G.mouse.y = 108, 214     -- straight below the frog
  kdown.space = false; Q.step(0.01)
  assert(fc().pts[5] == 100 and fc().pts[6] == 148 and P.props.hp == 80, 'aimed hop')
  land()
  -- released on the frog: cancelled
  hold(0.5, 108, 114)
  assert(H.flight == nil and not P.props.hopping and P.props.hp == 80, 'hop on the frog not cancelled')
  -- a mod raises max_distance: the hold charges at increase_rate (from 0.25 s)
  G.mudcow.hop.max_distance = 80
  hold(1.25, 300, 114)
  assert(fc().pts[5] == 180, 'charged hop: ' .. fc().pts[5])
  land()
  G.mudcow.hop.max_distance = 48
  -- too hungry: the short hop, free
  P.props.hp = 5
  tap(1.4, 0)
  assert(fc().pts[5] == 116 and P.props.hp == 5, 'hungry hop')
  land()
  P.props.hp = 100
  -- stops at a wall, and before deep water
  local col = game.collision
  local omx, otile = col.moveTileX, col.getTile
  col.moveTileX = function(m, inst, vx) return math.min(inst.x + vx, 120) end
  tap(1.4, 0)
  assert(fc().pts[5] == 120, 'wall: ' .. fc().pts[5])
  land()
  col.moveTileX = omx
  col.getTile = function(x) if x > 138 then return 'deep' end return 'grass' end
  tap(1.4, 0)
  assert(fc().pts[5] == 130, 'deep water: ' .. fc().pts[5])
  land()
  col.getTile = otile
  -- can't start in deep water or on a lily pad
  P.props.ground = 'deep'
  tap(1.4, 0)
  assert(H.flight == nil and keylog[1] == 'space', 'hopped in deep water')
  P.props.ground = 'grass'
  P.props.onpad = { oid = 'stepstone1' }
  tap(1.4, 0)
  assert(H.flight == nil, 'hopped on a lily pad')
  P.props.onpad = nil
  love.timer.getTime, love.keyboard.isDown = oget, oisdown
  P.scripts.step = nil
end
print('hop ok')

----------------------------------------------------------------
-- Croak and Tongue held (2026-12-15): tap = the game's own, held = charged
-- (Croak: the radius frogs hear it, Tongue: aimed reach), and the cost values
do
  local T = 100
  local oget, oisdown = love.timer.getTime, love.keyboard.isDown
  love.timer.getTime = function() return T end
  local kdown = {}
  love.keyboard.isDown = function(k) return kdown[k] == true end
  G.game_state, G.paused, G.book, G.gamepad = 'GAME', false, nil, false
  G.camera = { draw_x = 0, draw_y = 0 }
  G.highlighted_ui, G.highlighted_menu = nil, nil
  local P = G.player
  P.x, P.y, P.layer = 100, 100, 0
  P.props.vx, P.props.vy, P.props.ground = 0, 0, 'grass'
  P.props.hopping, P.props.curve, P.props.onpad, P.props.hp, P.props.max_hp = false, nil, nil, 100, 200
  P.scripts.step = function(self) end
  P.scripts.mudcow_hop = nil
  local H = Q.hop
  H.state, H.flight = nil, nil
  Q.step(0.01)
  local function hold(k, secs, mx, my)
    kdown[k] = true; press(k)
    T = T + secs; Q.step(0.01); P.scripts.step(P, 0.01)
    local spr = P.sprite_id
    G.mouse.x, G.mouse.y = mx or 0, my or 0
    kdown[k] = false; Q.step(0.01)
    return spr
  end
  -- Croak: the game's croak runs with distances scaled so its 64 px means
  -- the charged radius
  local dist = tn.util.distance
  press('r'); Q.step(0.01)
  assert(keylog[1] == 'mudcow_action' and P.props.hp == 100, 'croak tap')
  -- held, a mod gives max 128: charged 1 s past the hold = 96 px, costs 5
  G.mudcow.croak.max_distance = 128
  local spr = hold('r', 1.25)
  assert(spr == 'sp_player_ribbet', 'no croak pose while charging: ' .. tostring(spr))
  assert(keylog[1] == 'mudcow_action' and P.props.hp == 95, 'charged croak: ' .. tostring(keylog[1]) .. ' ' .. P.props.hp)
  assert(tn.util.distance == dist, 'distance not put back')
  G.mudcow.croak.max_distance = 64
  -- charge cost per second, only while the distance grows (64 -> 96 at
  -- 32 px/s = 1 s): held 2 s past the hold still costs 5 + 4 * 1
  G.mudcow.croak.charge_cost, G.mudcow.croak.max_distance = 4, 96
  assert(Q.hop.maxCost(G.mudcow.croak) == 9, 'derived max cost')
  P.props.hp = 100
  hold('r', 2.25)
  assert(P.props.hp == 91, 'charge cost stops at max distance: ' .. P.props.hp)
  G.mudcow.croak.charge_cost, G.mudcow.croak.max_distance = 0, 64
  -- no hunger + disable_if_no_resource: no charging, the plain croak on release
  P.props.hp = 2
  G.mudcow.croak.disable_if_no_resource = true
  P.sprite_id = 'sp_player_idle'
  spr = hold('r', 1)
  assert(spr ~= 'sp_player_ribbet' and keylog[1] == 'mudcow_action' and P.props.hp == 2, 'disabled croak charged')
  G.mudcow.croak.disable_if_no_resource = false
  P.props.hp = 100
  -- Tongue: tap = the game's eat; held = aimed, the bug at the tip eaten
  local eats = 0
  local eat0 = P.scripts.eat
  P.scripts.eat = function() eats = eats + 1 end
  P.scripts.mb_eat_wrapped = nil
  P.props.nom, P.props.can_nom, P.props.nomc = false, true, 0
  P.alarm = function() end
  press('f'); Q.step(0.01)
  assert(eats == 1 and P.props.hp == 100, 'tongue tap')
  -- a bug 16 px right of the frog's middle (124, 110): aimed right and a bit
  -- down, the tongue goes straight right (left / right only) and eats it
  G.progress = G.progress or {}
  G.progress.critters = G.progress.critters or {}
  G.progress.critters.critter3 = { eaten = 0 }
  G.dictionary.critter3 = G.dictionary.critter3 or { taste = 'sweet' }
  G.psystem_aobj = G.psystem_aobj or {}
  G.psystem_aobj.create = function() end
  game.class.fx = { new = function() return { props = {} } end }
  game.class.notification = { new = function() end }
  game.progress = game.progress or {}
  game.progress.checkAction = function() end
  game.progress.unlockAchievement = function() end
  G.audio = G.audio or { call = function() end }
  local gone = false
  local bug = _H.mkobj('critter3', 124, 110, {})
  bug.destroy = function() gone = true; bug.destroyed = true end
  -- charging: no pose of its own and walking allowed (her call, 2026-12-17)
  P.sprite_id = 'sp_player_walk'
  P.props.hopping = false
  local hopping_while
  kdown.f = true; press('f')
  T = T + 0.3; Q.step(0.01); P.scripts.step(P, 0.01)
  spr, hopping_while = P.sprite_id, P.props.hopping
  G.mouse.x, G.mouse.y = 200, 150
  kdown.f = false; Q.step(0.01)
  assert(spr == 'sp_player_walk' and not hopping_while, 'tongue charge froze / posed the frog')
  assert(gone and P.props.nom and P.props.hp == 125, 'aimed tongue did not eat: ' .. P.props.hp)
  assert(H.shot and H.shot.ux == 1 and H.shot.uy == 0 and H.shot.len == 16, 'tongue not straight right')
  -- drawn stretched, level
  local drawn
  local ok = H.drawTongue(function(id, f, x, y, rot, sx, sy) drawn = { rot, sx } end, 113, 110, 1)
  assert(ok and math.abs(drawn[1]) < 0.01 and drawn[2] > 1, 'tongue not stretched / level')
  -- aimed left: the frog turns left and the tongue goes straight left
  P.props.nom, P.props.can_nom = false, true
  hold('f', 0.3, 20, 60)
  assert(H.shot.ux == -1 and H.shot.uy == 0 and P.scale_x == -1, 'tongue not straight left')
  -- walking the other way while it's out: the frog keeps facing it, and the
  -- tongue is still drawn leftwards even if the game drew it facing right
  P.scale_x = 1
  P.scripts.step(P, 0.01)
  assert(P.scale_x == -1, 'frog turned away from its tongue')
  H.drawTongue(function(id, f, x, y, rot, sx) drawn = { rot, sx } end, 113, 110, 1)
  assert(drawn[1] == 0 and drawn[2] < 0, 'tongue drawn backwards: ' .. drawn[2])
  -- made long: base 4 columns, the middle column repeated, the tip 3
  local pts = H.tongueParts(100, 1, 20)
  assert(pts[1][1] == 0 and pts[1][2] == 4 and pts[1][3] == 100 and pts[1][4] == 1, 'tongue base')
  assert(pts[2][1] == 4 and pts[2][2] == 1 and pts[2][3] == 104 and pts[2][4] == 13, 'tongue middle')
  assert(pts[3][1] == 5 and pts[3][2] == 3 and pts[3][3] == 117 and pts[3][4] == 1, 'tongue tip')
  pts = H.tongueParts(100, -1, 20)
  assert(pts[2][3] == 96 and pts[2][4] == -13 and pts[3][3] == 83 and pts[3][4] == -1, 'tongue left')
  -- once it's back in, the next plain tongue is the game's own again
  P.props.nom = false
  Q.step(0.01)
  assert(H.shot == nil, 'stale charged tongue kept')
  -- released on the frog: cancelled
  local e0 = eats
  hold('f', 0.3, 108, 114)
  assert(eats == e0 and not P.props.nom and P.props.hp == 120, 'tongue on the frog not cancelled')
  -- Hop: disable_if_no_resource = no hop when hungry (the key goes on)
  G.mudcow.hop.disable_if_no_resource = true
  P.props.hp = 3
  P.props.vx = 1.4
  press('space'); Q.step(0.01)
  assert(H.flight == nil, 'hungry hop with disable_if_no_resource')
  G.mudcow.hop.disable_if_no_resource = false
  P.props.hp, P.props.vx = 100, 0
  P.scripts.eat = eat0
  P.scripts.mb_eat_wrapped = nil
  bug.destroyed = true
  love.timer.getTime, love.keyboard.isDown = oget, oisdown
  P.scripts.step = nil
  P.scripts.mudcow_hop = nil
end
print('croak + tongue charge ok')

-- Back presses a game button the way the engine clicks it, with its menu
-- (the game's home_back closes its menu: a nil menu crashed, 2026-12-17)
do
  local oldc = G.controller
  G.controller = G.controller or { props = {} }
  G.controller.props = G.controller.props or {}
  local c = G.controller.props
  local old = c.files
  local menu = { is_open = true }
  local got
  local b = { visible = true, scripts = {} }
  b.getMenu = function() return menu end
  b.scripts.click = function(self, btn, m) got = m; m.closed = true end
  menu.back = b
  c.files = menu
  local wait = G.remap
  G.remap = nil
  assert(Q.back() == true and got == menu and menu.closed, 'Back did not click with the menu')
  -- the save slots / New Game keep theirs as back_button
  menu.closed, got = nil, nil
  menu.back, menu.back_button = nil, b
  assert(Q.back() == true and got == menu, 'Back did not press back_button')
  c.files, G.remap = old, wait
  G.controller = oldc
end
print('back with menu ok')

-- on a gamepad: Hop aims with the Movement stick, Tongue with the right
-- stick (at rest: the way the frog faces); Back closes the inventory
do
  local H = Q.hop
  local ax = { leftx = 0.8, lefty = 0, rightx = 0, righty = 0 }
  local oj = G.joystick
  G.joystick = { getGamepadAxis = function(_, a) return ax[a] or 0 end }
  local P = { scale_x = -1, x = 0, y = 0 }
  local ux, uy = H.aimDir(P, { pad = true, kind = 'hop' })
  assert(ux == 1 and uy == 0, 'hop not aimed with the left stick')
  ax.leftx = 0
  assert(H.aimDir(P, { pad = true, kind = 'hop' }) == nil, 'hop with the stick at rest not cancelled')
  ux, uy = H.aimDir(P, { pad = true, kind = 'tongue' })
  assert(ux == -1 and uy == 0, 'pad tongue at rest not the facing way')
  ax.rightx = 0.9
  assert(H.aimDir(P, { pad = true, kind = 'tongue' }) == 1, 'pad tongue not aimed with the right stick')
  G.joystick = oj
  -- Back with only the inventory open closes it
  local om, st, pz = G.player.menu, G.game_state, G.paused
  G.player.menu = { is_open = true }
  G.game_state, G.paused, G.book, G.remap = 'GAME', false, nil, nil
  local oc = G.controller
  G.controller = { props = {} }
  Q.padMode('kb')
  assert(Q.runAct('back') == true, 'keyboard Back did not close the inventory')
  Q.padMode('pad')
  assert(Q.runAct('back') == true, 'gamepad Back did not close the inventory')
  Q.padMode('kb')
  G.player.menu, G.game_state, G.paused, G.controller = om, st, pz, oc
end
print('gamepad aim ok')

-- New Game on a gamepad: the highlight stays on the name box / Wake Up / Back
do
  local oc, st, gp = G.controller, G.game_state, G.gamepad
  local new = { is_open = true, ui = {} }
  local function btn() local u = { visible = true }; u.getMenu = function() return new end; return u end
  new.input, new.start, new.back_button = btn(), btn(), btn()
  local colour = btn()
  G.controller = { props = { new = new } }
  G.game_state, G.gamepad = 'HOME', true
  G.highlighted_ui = colour
  Q.step(0.01)
  assert(G.highlighted_ui == new.back_button, 'New Game highlight left on a colour')
  G.highlighted_ui = new.start
  Q.step(0.01)
  G.highlighted_ui = colour
  Q.step(0.01)
  assert(G.highlighted_ui == new.start, 'New Game highlight not put back where it was')
  G.controller, G.game_state, G.gamepad, G.highlighted_ui = oc, st, gp, nil
end
print('new game highlight ok')

-- on a gamepad: Hop aims with the Movement stick, Tongue with the right
-- stick (at rest: the way the frog faces); Back closes the inventory
do
  local H = Q.hop
  local ax = { leftx = 0.8, lefty = 0, rightx = 0, righty = 0 }
  local oj = G.joystick
  G.joystick = { getGamepadAxis = function(_, a) return ax[a] or 0 end }
  local P = { scale_x = -1, x = 0, y = 0 }
  local ux, uy = H.aimDir(P, { pad = true, kind = 'hop' })
  assert(ux == 1 and uy == 0, 'hop not aimed with the left stick')
  ax.leftx = 0
  assert(H.aimDir(P, { pad = true, kind = 'hop' }) == nil, 'hop with the stick at rest not cancelled')
  ux, uy = H.aimDir(P, { pad = true, kind = 'tongue' })
  assert(ux == -1 and uy == 0, 'pad tongue at rest not the facing way')
  ax.rightx = 0.9
  assert(H.aimDir(P, { pad = true, kind = 'tongue' }) == 1, 'pad tongue not aimed with the right stick')
  G.joystick = oj
  -- Back with only the inventory open closes it
  local om, st, pz = G.player.menu, G.game_state, G.paused
  G.player.menu = { is_open = true }
  G.game_state, G.paused, G.book, G.remap = 'GAME', false, nil, nil
  local oc = G.controller
  G.controller = { props = {} }
  Q.padMode('kb')
  assert(Q.runAct('back') == true, 'keyboard Back did not close the inventory')
  Q.padMode('pad')
  assert(Q.runAct('back') == true, 'gamepad Back did not close the inventory')
  Q.padMode('kb')
  G.player.menu, G.game_state, G.paused, G.controller = om, st, pz, oc
end

-- Interact on the auto target: a target the press removed (a chopped tree)
-- isn't put back as the game's highlight (the game draws it, 2026-12-17)
do
  local IA = Q.ia
  local tree = { x = 50, y = 50, bbox = { l = 0, t = 0, w = 16, h = 16 } }
  local oldm, oldc, oldh = G.mouse, G.camera, G.highlighted_obj
  G.mouse = { x = 0, y = 0, call = function() end }
  G.camera = { draw_x = 0, draw_y = 0 }
  G.highlighted_obj = tree
  IA.auto = tree
  IA.aimedPress(function() tree.destroyed = true end)
  assert(G.highlighted_obj == nil, 'removed target kept as the highlight')
  -- and a stale one is dropped on the next step
  G.highlighted_obj = tree
  IA.step()
  assert(G.highlighted_obj == nil, 'stale highlight kept')
  IA.auto = nil
  G.mouse, G.camera, G.highlighted_obj = oldm, oldc, oldh
end
-- the aim search skips a removed object still in the active list
do
  local P = G.player
  local px, py = P.x + 8, P.y + 8
  local gone = _H.mkobj('tree1', px + 10, py - 8, {})
  gone.bbox = { l = 0, t = 0, w = 16, h = 16 }
  gone.visible, gone.layer, gone.destroyed = true, P.layer, true
  local o = Q.padAimTarget(px, py, 1, 0)
  assert(o ~= gone, 'aim picked a removed object')
  gone.destroyed = nil; gone.visible = false
end
print('chopped target ok')

-- the game's settings file never gets a trigger (the game alone crashes on
-- one): swapped for its own default while it saves, then put back
do
  local seen
  local w = game.world
  local osave, oflag = w.saveSettings, w.mudcow_safe_save
  w.mudcow_safe_save = nil
  w.saveSettings = function() seen = { G.input.config.SHIFT[2], G.input.config.BOOK1[2] } end
  Q.patchSaveSettings()
  local s0, b0 = G.input.config.SHIFT[2], G.input.config.BOOK1 and G.input.config.BOOK1[2]
  G.input.config.SHIFT[2] = 'triggerright'
  G.input.config.BOOK1 = G.input.config.BOOK1 or { 'g', 'dpup' }
  G.input.config.BOOK1[2] = 'dpup'
  w.saveSettings()
  assert(seen[1] == 'leftshoulder' and seen[2] == 'dpup', 'a trigger went into the settings file: ' .. tostring(seen[1]))
  assert(G.input.config.SHIFT[2] == 'triggerright', 'trigger bind not put back')
  G.input.config.SHIFT[2] = s0
  if b0 then G.input.config.BOOK1[2] = b0 end
  w.saveSettings, w.mudcow_safe_save = osave, oflag
end
print('settings file trigger-safe ok')

-- New Game: while the name box is highlighted, keys that type go to the name
do
  local oldc, olds, oldu = G.controller, G.game_state, G.highlighted_ui
  local input = {}
  G.controller = { props = { new = { is_open = true, input = input } } }
  G.game_state, G.highlighted_ui = 'HOME', input
  assert(Q.namingKey('e') and Q.namingKey('q') and Q.namingKey('space'), 'letters not kept for the name')
  assert(not Q.namingKey('escape') and not Q.namingKey('return'), 'escape / enter kept for the name')
  G.highlighted_ui = nil
  assert(not Q.namingKey('e'), 'name box not highlighted, yet E kept')
  G.controller, G.game_state, G.highlighted_ui = oldc, olds, oldu
end
print('new game naming ok')
