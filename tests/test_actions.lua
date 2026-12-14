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
local books = {}
game.ui.openBooks = function(oid, key) table.insert(books, oid or ('key:' .. tostring(key))) end
local target = nil
game.ui.setTarget = function(m) target = m end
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
press('r')
assert(keylog[1] == 'mudcow_action' and heldlog.SPACE, 'R did not ribbit')
press('space')
assert(keylog[1] == 'space' and not heldlog.SPACE, 'Space still ribbits')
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
