-- Interact (a key, default E) and Auto Target (keyboard): the nearest thing
-- from the frog towards the mouse, only for Interact; hover comes first
local G = game.g
local seen = {}
game.event.key = function(k) table.insert(seen, { key = k }) end
game.event.mouse = function(mtype, x, y, btn)
  table.insert(seen, { mouse = mtype, btn = btn, obj = G.highlighted_obj, mx = G.mouse.x, my = G.mouse.y })
end
game.world.resetGame = function() end; game.world.saveSettings = function() end
local tip_err   -- the "can't be reached" text the game sees while it builds the tooltip
game.ui.getTooltip = function() tip_err = G.locale and G.locale.error_too_far end
game.gamepad = { findJoysticks = function() end }
game.event.gamepad = function() end
game.world.pauseGame = function() end
G.input = setmetatable({ config = { INVENTORY = { 'b', 'start' }, TARGET = { 'q', '' }, SHIFT = { 'lshift', 'leftshoulder' },
  ESCAPE = { 'escape', 'b' } }, mode = 1 }, tn.class.input)
G.audio = { call = function() end }
G.mods = {}
G.camera = { draw_x = 0, draw_y = 0 }
G.mouse = { x = 0, y = 0, props = { in_range = true, held = false }, call = function() end }
G.gamepad = false
local hand = { props = { item = 'axe1' } }
G.player = _H.mkobj('player', 100, 100, { bbox = { l = 0, t = 0, w = 16, h = 16 } })
G.player.scripts.equipped = function() return hand end
local tree = _H.mkobj('tree1', 140, 92, { bbox = { l = 0, t = 0, w = 16, h = 16 } })   -- right of the frog
local Q = loadMod(MODS .. '/MudcowCore/mod.lua', 'mods/MudcowCore')

local down = {}
love.keyboard.isDown = function(k) return down[k] == true end
-- a game step: its hover pick (none here), its tooltip (Core's pick runs
-- there), then the mods' step
local function step() G.highlighted_obj = nil; game.ui.getTooltip(); Q.step(0.01) end

-- mouse far to the right, over nothing: the tree is the auto target
G.mouse.x, G.mouse.y = 300, 108
step()
assert(G.highlighted_obj == tree, 'tree not auto targeted')
-- left click is Interact's second bind (her default, 2026-12-17): with a
-- target it's an aimed press on it, like E
local mdown = false
local oisdown = love.mouse.isDown
love.mouse.isDown = function(b) return b == 1 and mdown end
seen = {}
mdown = true
game.event.mouse('pressed', 300, 108, 1)
assert(seen[1] and seen[1].mouse == 'pressed' and seen[1].obj == tree and seen[1].mx == 148, 'left click did not act on the auto target')
assert(seen[2] == nil, 'the real click went on too')
mdown = false
game.event.mouse('released', 300, 108, 1)
step()
-- without left click on Interact: the game's own click
Q.act.setKey('interact', 2, '')
step()
seen = {}
game.event.mouse('pressed', 300, 108, 1)
assert(seen[1].mouse == 'pressed' and seen[1].obj == nil, 'a click acted on the auto target while unbound')
game.event.mouse('released', 300, 108, 1)
Q.act.setKey('interact', 2, nil)
love.mouse.isDown = oisdown
-- E: a left press aimed at the tree; Interact takes the key
step()
seen = {}
down.e = true
game.event.key('e', 'e', false)
assert(seen[1].mouse == 'pressed' and seen[1].btn == 1 and seen[1].obj == tree, 'Interact did not press on the tree')
assert(seen[1].mx == 148 and seen[1].my == 100, 'not aimed at the tree: ' .. seen[1].mx .. ',' .. seen[1].my)
assert(G.mouse.x == 300, 'cursor not put back')
assert(seen[2] == nil, 'Interact acted, yet the key went on to the game (the first action that acts takes it)')
-- let go: released
seen = {}
down.e = false
step()
assert(seen[1] and seen[1].mouse == 'released', 'no release')
-- another button pressed (the game re-presses held ones from its tick, mid
-- step): the game doesn't see the auto target, and it's put back after
step()
assert(G.highlighted_obj == tree, 'no auto target')
seen = {}
game.event.mouse('pressed', 300, 108, 4)
assert(seen[1] and seen[1].obj == nil, 'the game saw the auto target')
assert(G.highlighted_obj == tree, 'auto target not put back (flicker)')
game.event.mouse('released', 300, 108, 4)
-- mouse the other way: nothing
G.mouse.x = 0
step()
assert(G.highlighted_obj == nil, 'targeted behind the frog')
-- hover comes first: the game's own pick stays (in reach)
local rock = _H.mkobj('rock1', 60, 100, { bbox = { l = 0, t = 0, w = 16, h = 16 } })
G.mouse.x = 68
G.highlighted_obj = rock
game.ui.getTooltip(); Q.step(0.01)
assert(G.highlighted_obj == rock, 'hover lost')
-- something far under the mouse isn't hovered: Auto Target takes over, and
-- the game builds no "can't be reached" (her call, 2026-12-17)
G.locale = G.locale or {}
G.locale.error_too_far = "Can't reach"
local far = _H.mkobj('rock1', 290, 100, { bbox = { l = 0, t = 0, w = 16, h = 16 } })
G.mouse.x = 298
G.highlighted_obj = far
game.ui.getTooltip()
assert(G.highlighted_obj == tree, 'far hover kept over the auto target')
assert(tip_err == '', 'still "can\'t be reached" with Auto Target on')
assert(G.locale.error_too_far == "Can't reach", 'text not put back')
Q.step(0.01)
far.destroyed, far.visible = true, false
-- setting off: no auto target
Q.cfg = nil
local entry = game.g.mudcow.settings.MudcowCore
entry.cfg.auto_target = false
step()
assert(G.highlighted_obj == nil, 'auto target while off')
entry.cfg.auto_target = true
-- holding something placeable: the mouse places, no auto target
G.dictionary.crate1 = { oid = 'crate1', placeable = true }
hand.props.item = 'crate1'
step()
assert(G.highlighted_obj == nil, 'auto target while placing')
print('interact ok')
