-- Mudcow Core
--
-- Second keybinds: adds a second keyboard (or extra mouse button) binding to
-- every action in the game's Controls menu, which is widened with a second column
-- of key slots. Left click a slot and press a key to bind it, right click to clear.
--
-- Mod settings: the Modding menu is widened and any Mudcow mod with settings gets
-- a wrench button beside its tick and cross to change its settings in game. An
-- orange note asks for a restart after mods are switched on or off (or a setting
-- marked restart = true changes).
--
-- Shops: every vendor gets tabs (Tools, Machines, Furniture) and Craft / Buy /
-- Sell modes, from shops/<vendor>.json; other mods change them through
-- game.g.mudcow.shops. Also the Crafting Bench, a placeable vendor-less shop.
--
-- Core's settings: Hopert sells the bench (off by default), hide the yellow (!)
-- on local mods, and a Hide HUD key (F1) that toggles the game's photo mode
-- (Esc also leaves it).
--
-- Adds Ribbit (Space) and Tongue (right click) to the Controls menu. Ribbit is the
-- game's own action; Tongue is hard-wired to right click in the game, so its
-- binds are kept here and pressing one eats like a right click does.
--
-- Also fixes vanilla bugs: the Controls menu's "Reset Mappings" button never
-- saved, so the old binds came back on restart (it now saves), and mod cards
-- scrolled out of the Modding list stole the hover from Back and the links.
--
-- All mods share one global environment, so everything here is local.

local M = {}

local ACTIONS = {
  { 'UP', 'Move up' },
  { 'DOWN', 'Move down' },
  { 'LEFT', 'Move left' },
  { 'RIGHT', 'Move right' },
  { 'INVENTORY', 'Inventory' },
  { 'TARGET', 'Target' },
  { 'RESPAWN', 'Respawn' },
  { 'BOOK1', 'Book 1' },
  { 'BOOK2', 'Book 2' },
  { 'BOOK3', 'Book 3' },
  { 'BOOK4', 'Book 4' },
  { 'ESCAPE', 'Back / menu' },
  { 'SHIFT', 'Shift' },
  { 'TRASH', 'Trash item' },
  { 'ARROW_UP', 'Arrow up' },
  { 'ARROW_DOWN', 'Arrow down' },
  { 'ARROW_LEFT', 'Arrow left' },
  { 'ARROW_RIGHT', 'Arrow right' },
  { 'SPACE', 'Space' },
}

local DATA_FILE = 'dual_binds.json'
local TONGUE_DEFAULT = 'mouse2'   -- right click, the game's own tongue button
local RESERVED = { escape = true, ['/'] = true }

local binds = {}          -- [ACTION] = 'key' or 'mouseN'
local binding = nil       -- action currently waiting for a key
local menuMouse           -- defined with the Controls menu code below
local pauseEscape                  -- defined with the pause menu code below
local worldBlocked                 -- defined with the pause menu code below
local settingsEscape               -- defined with the tabbed Settings code below
local CTRL                         -- Controls subtabs + Quickstack, defined with the Controls menu code below

-- Input mode follows the last real press (her rule, 2026-12-12): a gamepad
-- button switches to gamepad mode with that controller; a keyboard key or mouse
-- button switches back. Stick or mouse movement and the wheel never switch.
-- The game turns gamepad mode on while its chosen controller
-- (settings.joystick) is connected, checked every step in
-- game.gamepad.findJoysticks; Core only tells it which mode is wanted.
local PAD = { want = 'kb', guid = nil, busy = false }
function PAD.apply()
  if game.gamepad and game.gamepad.findJoysticks and game.g.player and game.g.controller then
    game.gamepad.findJoysticks()
  end
end
function PAD.keyboard()
  if PAD.busy or PAD.want == 'kb' then return end
  PAD.want = 'kb'
  PAD.apply()
end
function PAD.gamepad(joystick)
  local guid = joystick and joystick.getGUID and joystick:getGUID()
  if not guid or (PAD.want == 'pad' and PAD.guid == guid) then return end
  PAD.want, PAD.guid = 'pad', guid
  PAD.apply()
end
-- lily pad stepping stones on a gamepad (her call, 2026-12-12): each of the
-- (up to 4) stones the game offers gets the d-pad direction it lies in, seen
-- from the pad you're on, and its prompt is that d-pad arrow (the game used
-- A / X / Y / B). A still hops to the central pad.
PAD.STONE_DIRS = { up = { 0, -1, 'sp_mudcow_gp_dpup' }, down = { 0, 1, 'sp_mudcow_gp_dpdown' },
  left = { -1, 0, 'sp_mudcow_gp_dpleft' }, right = { 1, 0, 'sp_mudcow_gp_dpright' } }
PAD.stone_dir = {}   -- [stone] = 'up' | 'down' | 'left' | 'right'
local function centre(o) return o.x + o.bbox.l + o.bbox.w / 2, o.y + o.bbox.t + o.bbox.h / 2 end
function PAD.assignStones()
  PAD.stone_dir = {}
  local from = game.g.player and game.g.player.props.hopping_target
  if not from or not from.bbox then return end
  local fx, fy = centre(from)
  local pairs_ = {}
  for _, o in pairs(game.g.stepstone_options or {}) do
    if o and o.bbox then
      local ox, oy = centre(o)
      local dx, dy = ox - fx, oy - fy
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 0 then
        for dir, d in pairs(PAD.STONE_DIRS) do
          table.insert(pairs_, { o = o, dir = dir, score = (dx * d[1] + dy * d[2]) / len })
        end
      end
    end
  end
  -- best fits first; each stone and each direction used once
  table.sort(pairs_, function(a, b) return a.score > b.score end)
  local used = {}
  for _, p in ipairs(pairs_) do
    if not PAD.stone_dir[p.o] and not used[p.dir] then
      PAD.stone_dir[p.o] = p.dir
      used[p.dir] = p.o
    end
  end
  -- prompts: the stone's own draw runs without the game's button prompt, then ours
  for o in pairs(PAD.stone_dir) do
    if o.scripts and o.scripts.draw and not o.mudcow_dpad then
      o.mudcow_dpad = true
      local orig = o.scripts.draw
      o.scripts.draw = function(self, ...)
        local opts = game.g.stepstone_options
        game.g.stepstone_options = {}
        local ok, res = pcall(orig, self, ...)
        game.g.stepstone_options = opts
        if not ok then error(res, 0) end
        local dir = PAD.stone_dir[self]
        if dir and game.g.gamepad and game.g.player and game.g.player.props.onpad ~= nil
          and not game.g.cutscene and not game.g.credits then
          local sx = math.floor(self.x - game.g.camera.draw_x)
          local sy = math.floor(self.y - game.g.camera.draw_y)
          tn.draw.sprite(PAD.STONE_DIRS[dir][3], 1, sx + self.bbox.l + math.floor(self.bbox.w / 2) - 8, sy + self.bbox.t - 13)
        end
        return res
      end
    end
  end
end
-- a d-pad press on a pad hops to the stone in that direction
function PAD.stonePress(gtype, button)
  local p = game.g.player
  if gtype ~= 'pressed' or not p or p.props.onpad == nil or game.g.book ~= nil or game.g.paused then return false end
  if p.props.curve ~= nil then return false end
  local dir = ({ dpup = 'up', dpdown = 'down', dpleft = 'left', dpright = 'right' })[button]
  if not dir or not next(PAD.stone_dir) then return false end
  for o, d in pairs(PAD.stone_dir) do
    if d == dir and game.collision.useStepstone then game.collision.useStepstone(o) end
  end
  return true
end

-- Gamepad binds (her design, 2026-12-12): every job a gamepad button does in
-- the game is bound on its own, and one button may hold several jobs. A press
-- is handed to the game as the game's own button for each job bound to it
-- whose situation applies (the game's own conditions, ev_gamepad.lua). Fixed:
-- the d-pad / A / B while a menu, the inventory or a book is open (navigation),
-- both sticks' movement, LT / RT (Expand Tooltips: the game reads the triggers
-- directly).
-- her gamepad glyphs (mudcow_glyphs.png, sprites made in M.load): the sprite
-- and its width (shoulders / triggers are 32 wide) for a button on the
-- controller type (1 Xbox, 2 Switch, 3 PlayStation, 4 Steam Deck)
function PAD.glyph(b)
  local t = game.g.gamepad_type or 1
  if b == 'a' or b == 'b' or b == 'x' or b == 'y' then return 'sp_mudcow_gp_' .. b .. t, 16 end
  local style = (t == 3) and 'ps' or 'xb'
  local wide = ({ leftshoulder = 'lb', rightshoulder = 'rb', lefttrigger = 'lt', righttrigger = 'rt',
    triggerleft = 'lt', triggerright = 'rt' })[b]
  if wide then return 'sp_mudcow_gp_' .. wide .. '_' .. style, 32 end
  if b == 'back' then return (t == 2) and 'sp_mudcow_gp_minus' or 'sp_mudcow_gp_view', 16 end
  if b == 'start' then return (t == 2) and 'sp_mudcow_gp_plus' or 'sp_mudcow_gp_menu', 16 end
  local other = ({ dpup = 'dpup', dpdown = 'dpdown', dpleft = 'dpleft', dpright = 'dpright', dpad = 'dpad',
    leftstick = 'lpress', rightstick = 'rpress', lstick = 'ltilt', rstick = 'rtilt' })[b]
  if other then return 'sp_mudcow_gp_' .. other, 16 end
  return nil, 0
end

local function hlSlot() local u = game.g.highlighted_ui return u ~= nil and u.type == 'slot' end
local function inGame() return game.g.game_state == 'GAME' end
PAD.JOBS = {
  { id = 'pause', vb = 'back', label = 'Pause', tip = 'Opens the pause menu.',
    ctx = function() return inGame() and not game.g.paused end },
  { id = 'close', vb = 'b', label = 'Close', tip = 'Closes the open window, book or inventory.',
    ctx = function() return not PAD.menuCtx() end },
  { id = 'book1', vb = 'dpup', label = 'Books', tip = 'Opens the four books (out in the world).', ctx = function() return inGame() and not PAD.menuCtx() end },
  { id = 'book2', vb = 'dpleft', ctx = function() return inGame() and not PAD.menuCtx() end },
  { id = 'book3', vb = 'dpdown', ctx = function() return inGame() and not PAD.menuCtx() end },
  { id = 'book4', vb = 'dpright', ctx = function() return inGame() and not PAD.menuCtx() end },
  { id = 'claim', vb = 'x', label = 'Claim Quest', tip = 'In the quest book: next page, or claim a finished quest.',
    ctx = function() local b = game.g.book return b ~= nil and b.props.oid == 'book1' and b.button_next and b.button_next.props.valid end },
  { id = 'menuhelp', vb = 'y', label = 'Menu Help', tip = 'Shows the help of the window you are in.',
    ctx = function() return inGame() and game.g.highlighted_menu ~= nil and not hlSlot() end },
  { id = 'clearpick', vb = 'x', label = 'Clear Choice', tip = 'Clears a picked option (Predictor, Projector).',
    ctx = function() local u = game.g.highlighted_ui return u ~= nil and u.type == 'pick' end },
  { id = 'interact', vb = 'a', label = 'Interact', tip = 'Uses what you hold, or interacts with what is highlighted.',
    ctx = function() return not PAD.menuCtx() end },
  { id = 'eat', vb = 'x', label = 'Eat', tip = 'Catches and eats a bug in front of you.',
    ctx = function() return inGame() and game.g.highlighted_ui == nil end },
  { id = 'ribbit', vb = 'rightstick', label = 'Ribbit', tip = 'Ribbit! Nearby frogs answer.',
    ctx = function() return inGame() and not hlSlot() end },
  { id = 'quickstore', vb = 'y', label = 'Quick Store', tip = 'Stores your inventory into crates nearby.',
    ctx = function() return inGame() and game.g.highlighted_menu == nil end },
  { id = 'trade', vb = 'x', label = 'Shop Trade', tip = 'Trades in the shop you have open.',
    ctx = function() local m = game.g.highlighted_menu return m ~= nil and m.inst ~= nil and m.inst.oid:find('npc') ~= nil and m.props.trade ~= nil end },
  { id = 'inventory', vb = 'start', label = 'Inventory', tip = 'Opens and closes your inventory.',
    ctx = function() return inGame() and not game.g.paused end },
  { id = 'hotbarl', vb = 'leftshoulder', label = 'Hotbar Left', tip = 'Selects the hotbar slot to the left.', ctx = inGame },
  { id = 'hotbarr', vb = 'rightshoulder', label = 'Hotbar Right', tip = 'Selects the hotbar slot to the right.', ctx = inGame },
  { id = 'snap', def = 'leftshoulder', label = 'Snap/Transfer', tip = 'Hold to snap placing to the grid, or to move whole stacks between windows.' },
  { id = 'quickmove', vb = 'x', label = 'Quick Move', tip = 'On a slot: moves it to the other window, or drops half of what you hold.',
    ctx = function() return inGame() and hlSlot() end },
  { id = 'dropone', vb = 'y', label = 'Drop One', tip = 'On a slot: drops one of what you hold.',
    ctx = function() return inGame() and game.g.highlighted_menu ~= nil and hlSlot() end },
  { id = 'sort', vb = 'rightstick', label = 'Sort / Gather', tip = 'On an empty slot: sorts the window. On an item: gathers all of it (and opens backpacks).',
    ctx = function() return inGame() and hlSlot() end },
  { id = 'trash', vb = 'leftstick', label = 'Trash Item', tip = 'On a slot in your inventory: trashes it.',
    ctx = function() return inGame() and hlSlot() and game.g.player and game.g.player.props.open end },
  { id = 'photo', def = '', label = 'Photo Mode', tip = 'Hides the HUD, the cursor and your frog for screenshots. Press it again to bring them back.' },
  -- held: Core expands the tooltips (the game's own trigger reading is hidden)
  { id = 'tooltips', def = 'triggerleft', label = 'Expand Tooltips', tip = 'Hold to see the long tooltips.' },
}
PAD.JOB = {}
for _, j in ipairs(PAD.JOBS) do PAD.JOB[j.id] = j end
PAD.BINDABLE = { a = true, b = true, x = true, y = true, back = true, start = true, leftshoulder = true, rightshoulder = true,
  leftstick = true, rightstick = true, dpup = true, dpdown = true, dpleft = true, dpright = true,
  triggerleft = true, triggerright = true }
-- is the game's button v held, as the button(s) bound to its jobs: a press
-- handed on as v counts while its own button is down; otherwise v itself
function PAD.heldAs(real, v)
  for p, sent in pairs(PAD.sent) do
    for _, x in ipairs(sent) do
      if x == v and PAD.isDown(p, real) then return true end
    end
  end
  if PAD.sent[v] ~= nil then return false end
  local ok, down = pcall(real.isGamepadDown, real, v)
  return ok and down
end
-- a stand-in for the joystick whose triggers read 0 and whose buttons read as
-- their binds (the game re-presses a held A / X / d-pad on a timer if still down)
function PAD.noTriggers(real)
  return setmetatable({
    getGamepadAxis = function(_, axis)
      if axis == 'triggerleft' or axis == 'triggerright' then return 0 end
      return real:getGamepadAxis(axis)
    end,
    isGamepadDown = function(_, v) return PAD.heldAs(real, v) end,
  }, { __index = function(_, k)
    local v = real[k]
    if type(v) == 'function' then return function(_, ...) return v(real, ...) end end
    return v
  end })
end

-- right stick out in the world (her design, 2026-12-12): it sets a direction
-- that stays after letting go. Holding something placeable, the placement spot
-- is one tile from the frog that way; otherwise the target is the nearest thing
-- that way (the game's own pick before the first push, or when nothing's there)
PAD.AIM_DEAD = 0.5
PAD.AIM_REACH = 64          -- the game's own gamepad reach
PAD.AIM_CONE = 0.64         -- cos of 50 degrees either side
local function placing(p, eq)
  local def = game.g.dictionary[eq]
  if def and (def.placeable or def.floor or def.carpet) then return true end
  if eq == 'fishingrod' then return true end
  -- frogs and buckets are placed unless the game picked a quick target for them
  return (eq == 'frog' or eq:find('bucket') == 1) and game.g.highlighted_obj == nil
end
local function aimTarget(px, py, sx, sy)
  local best, best_score = nil, nil
  local p = game.g.player
  local eq = p:call('equipped').props.item
  tn.util.withObjs(function(o)
    if o.disabled or not o.visible or o == p or o.oid == 'player' or o.oid == 'room' then return end
    if o.layer ~= p.layer and o.oid ~= 'lift' then return end
    if (o.oid:find('decor') == 1 and o.oid ~= 'decor289' and o.oid ~= 'decor299' and o.oid ~= 'decor300'
      and o.oid ~= 'decor301' and o.oid ~= 'decor302' and o.oid ~= 'decor306' and o.oid ~= 'decor313') or o.oid:find('plants') then return end
    if o.oid:find('stepstone') or not o.bbox then return end
    if p.props.onpad and o ~= game.g.centralpad then return end
    if eq:find('net') and (o.class == 'MENUOBJ' or o.oid:find('seat')) then return end
    local d = game.g.dictionary[o.oid]
    if eq:find('net') and d and d.pickable and d.pickable ~= '' then return end
    if o.oid == 'frog' and o.props.pet and (eq:find('hammer') or eq == 'icepick') then return end
    local ox = o.x + o.bbox.l + o.bbox.w / 2
    local oy = o.y + o.bbox.t + o.bbox.h / 2
    local dx, dy = ox - px, oy - py
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 1 or dist >= PAD.AIM_REACH then return end
    local dot = (dx * sx + dy * sy) / dist
    if dot < PAD.AIM_CONE then return end
    local score = dist * (2 - dot)
    if not best_score or score < best_score then best, best_score = o, score end
  end)
  return best
end
function PAD.aimStick(real)
  local p = game.g.player
  if not p or game.g.game_state ~= 'GAME' or PAD.menuCtx() then return end
  local rx, ry = real:getGamepadAxis('rightx'), real:getGamepadAxis('righty')
  local mag = math.sqrt(rx * rx + ry * ry)
  local pushed = mag > PAD.AIM_DEAD
  local eq = p:call('equipped').props.item
  local cam = game.g.camera
  if pushed then PAD.aim = math.atan2(ry, rx) end
  if placing(p, eq) then
    local a = PAD.aim or ((p.scale_x == -1) and math.pi or 0)
    game.g.mouse.x = math.floor(p.x + 8 + math.cos(a) * 16 - cam.draw_x)
    game.g.mouse.y = math.floor(p.y + 16 + math.sin(a) * 16 - cam.draw_y)
  elseif PAD.aim then
    local o = aimTarget(p.x + 8, p.y + 8, math.cos(PAD.aim), math.sin(PAD.aim))
    if o then
      game.g.highlighted_obj = o
      game.g.mouse.x = math.floor(o.x - cam.draw_x)
      game.g.mouse.y = math.floor(o.y - cam.draw_y)
    end
  end
end

-- is a bound button held right now (triggers are axes)
function PAD.isDown(b, j)
  j = j or game.g.joystick
  if not j or not b or b == '' then return false end
  if b == 'triggerleft' or b == 'triggerright' then return j:getGamepadAxis(b) > 0.3 end
  local ok, down = pcall(j.isGamepadDown, j, b)
  return ok and down
end
PAD.FILE = 'gamepad_binds.json'
PAD.RETRIGGER = { a = true, x = true, dpup = true, dpdown = true, dpleft = true, dpright = true }
PAD.HOLD_B = 0.5     -- seconds of holding B that back out of a bind
function PAD.stepWait()
  if PAD.b_down and PAD.wait and love.timer.getTime() - PAD.b_down >= PAD.HOLD_B then
    PAD.wait = nil
    game.g.audio:call('play', 'click')
  end
end
PAD.binds = {}       -- [job id] = button, only where changed from the default
PAD.sent = {}        -- [pressed button] = the game's buttons it was handed as
function PAD.bindOf(id)
  local b = PAD.binds[id]
  if b ~= nil then return b end
  local j = PAD.JOB[id]
  return j and (j.def or j.vb) or ''
end
function PAD.setBind(id, button)
  local j = PAD.JOB[id]
  if not j then return end
  if button == nil or button == (j.def or j.vb) then PAD.binds[id] = nil else PAD.binds[id] = button end
  mod.save(PAD.binds, PAD.FILE)
end
-- the game's own "a menu is open" for the d-pad (navigation instead of books)
function PAD.menuCtx()
  local g = game.g
  if g.game_state ~= 'GAME' or g.paused or g.book ~= nil then return true end
  if g.player and g.player.props.open then return true end
  local open = false
  tn.util.withObjs(function(o)
    if o.class == 'MENUOBJ' and o.menu and o.menu.is_open then open = true end
    if o.oid == 'picker' and o.is_open then open = true end
    if o.dialogue and o.dialogue.is_open then open = true end
  end)
  return open
end
PAD.NAV = { a = true, b = true, dpup = true, dpdown = true, dpleft = true, dpright = true,
  triggerleft = true, triggerright = true }   -- the game's own in menus (e.g. the New Game colours)
-- hand a press / release to the game as the buttons of its jobs
function PAD.translate(orig, gtype, joystick, button, ...)
  -- the stick's d-pad is the game's own (polled every step)
  if button:sub(-1) == '2' or not PAD.BINDABLE[button] then
    return orig(gtype, joystick, button, ...)
  end
  -- the triggers repeat 'pressed' every step while held: hand them on once
  if gtype == 'pressed' and PAD.sent[button] then return nil end
  if gtype == 'released' then
    local sent = PAD.sent[button]
    if not sent then return orig(gtype, joystick, button, ...) end
    PAD.sent[button] = nil
    for _, v in ipairs(sent) do orig('released', joystick, v, ...) end
    return nil
  end
  -- menus keep the d-pad / A / B as they are
  if PAD.NAV[button] and PAD.menuCtx() then return orig(gtype, joystick, button, ...) end
  local send, seen = {}, {}
  for _, j in ipairs(PAD.JOBS) do
    if PAD.bindOf(j.id) == button then
      if j.id == 'photo' and inGame() and PAD.togglePhoto then PAD.togglePhoto()
      elseif j.vb and not seen[j.vb] and j.ctx and j.ctx() then
        seen[j.vb] = true
        table.insert(send, j.vb)
      end
    end
  end
  PAD.sent[button] = send
  for _, v in ipairs(send) do orig('pressed', joystick, v, ...) end
  return nil
end

function PAD.patch()
  if PAD.patched or not (game.gamepad and game.gamepad.findJoysticks and game.event.gamepad) then return end
  PAD.patched = true
  -- on a lily pad the game's gamepad target is only ever a stepping stone (they
  -- were picked with A/X/Y/B); with the stones on the d-pad, target the usual
  -- things (bugs for the net, ...) instead. The central pad still comes first.
  if game.gamepad.setHighlighted then
    local vanilla = game.gamepad.setHighlighted
    local function pick(...)
      local res = vanilla(...)
      local p = game.g.player
      local h = game.g.highlighted_obj
      if not p or p.props.onpad == nil or (h and (h.oid == 'centralpad' or h.oid == 'centralpool')) then return res end
      local onpad = p.props.onpad
      local off = {}
      for _, st in ipairs(game.g.stepstones or {}) do
        if not st.disabled then st.disabled = true; table.insert(off, st) end
      end
      p.props.onpad = nil
      local ok, err = pcall(vanilla, ...)
      p.props.onpad = onpad
      for _, st in ipairs(off) do st.disabled = false end
      if not ok then error(err, 0) end
      return res
    end
    game.gamepad.setHighlighted = function(...)
      -- the game nudges placement / floor targeting one tile with LT / RT: it
      -- runs with the triggers hidden, and Core sends the trigger presses itself
      -- (the game polls them in this same function) so trigger binds still work
      local real = game.g.joystick
      if real then game.g.joystick = PAD.noTriggers(real) end
      PAD.in_pick = true   -- the game's own trigger events from in here read 0: ignored
      local ok, res = pcall(pick, ...)
      PAD.in_pick = false
      game.g.joystick = real
      if not ok then error(res, 0) end
      if real then
        for _, t in ipairs({ 'triggerleft', 'triggerright' }) do
          game.event.gamepad(real:getGamepadAxis(t) > 0.3 and 'pressed' or 'released', real, t)
        end
        PAD.aimStick(real)
      end
      return res
    end
  end
  if game.collision and game.collision.setStepstones then
    local set = game.collision.setStepstones
    game.collision.setStepstones = function(...)
      local res = set(...)
      PAD.assignStones()
      return res
    end
  end
  local find = game.gamepad.findJoysticks
  game.gamepad.findJoysticks = function(...)
    local s = game.g.settings
    if PAD.want == 'pad' and PAD.guid then
      s.joystick = PAD.guid
      return find(...)
    end
    -- keyboard mode: hide the chosen controller from the game for this check
    local saved = s.joystick
    s.joystick = nil
    local ok, res = pcall(find, ...)
    s.joystick = saved
    if not ok then error(res, 0) end
    return res
  end
  local orig = game.event.gamepad
  game.event.gamepad = function(gtype, joystick, button, ...)
    -- the game polls the triggers inside setHighlighted, which runs with them
    -- hidden: those events are wrong (Core sends the real ones right after)
    if PAD.in_pick and (button == 'triggerleft' or button == 'triggerright') then return nil end
    -- a real button (the stick only makes presses once gamepad mode is on)
    if gtype == 'pressed' and not PAD.busy then PAD.gamepad(joystick) end
    -- binding a job in the Gamepad tab: the next button press is the new bind;
    -- B binds on release, held (PAD.HOLD_B) it backs out instead
    PAD.swallow = PAD.swallow or {}
    if PAD.wait and gtype == 'pressed' and button == 'b' then
      PAD.b_down = love.timer.getTime()
      PAD.swallow.b = true
      return nil
    end
    if gtype == 'released' and button == 'b' and PAD.b_down then
      PAD.b_down = nil
      PAD.swallow.b = nil
      if PAD.wait then
        PAD.setBind(PAD.wait, 'b')
        PAD.wait = nil
        game.g.audio:call('play', 'click')
      end
      return nil
    end
    if PAD.wait and gtype == 'pressed' and PAD.BINDABLE[button] then
      PAD.setBind(PAD.wait, button)
      PAD.wait = nil
      PAD.swallow[button] = true
      game.g.audio:call('play', 'click')
      return nil
    end
    -- a press used for a bind: nothing until it's let go (triggers repeat)
    if PAD.swallow[button] then
      if gtype == 'released' then PAD.swallow[button] = nil end
      return nil
    end
    -- Core's own menus handle the d-pad and B themselves
    if PAD.nav and PAD.nav(gtype, button) then return nil end
    -- on a lily pad the d-pad picks the stones
    if PAD.stonePress(gtype, button) then return nil end
    -- the game's own re-press of a held button (from inside setHighlighted) is
    -- already the game's button: straight to the game
    if PAD.in_pick and gtype == 'pressed' and PAD.RETRIGGER[button] then
      PAD.busy = true
      local ok, res = pcall(orig, gtype, joystick, button, ...)
      PAD.busy = false
      if not ok then error(res, 0) end
      return res
    end
    -- anything the game does for this press (the A button fakes a left click)
    -- is not a keyboard / mouse press; on a pad X / Y / B no longer pick stones
    -- (the game's own hop to the central pad on A stays)
    PAD.busy = true
    local opts = game.g.stepstone_options
    local on_pad = game.g.player and game.g.player.props.onpad ~= nil and opts and next(opts) ~= nil
    local none = {}
    if on_pad then game.g.stepstone_options = none end
    local ok, res = pcall(PAD.translate, orig, gtype, joystick, button, ...)
    -- put the stones back unless the game set new ones meanwhile
    if on_pad and game.g.stepstone_options == none then game.g.stepstone_options = opts end
    PAD.busy = false
    if not ok then error(res, 0) end
    return res
  end
end
local flash = {}          -- [ACTION] = time left showing the error state
local block_rclick_eat = false    -- set while a right click goes through the game

-- Core's own settings (wrench in the Modding menu)
local CORE_SETTINGS_FILE = 'mudcow_settings_MudcowCore.json'
local core_cfg = {
  sell_bench = false,        -- Hopert sells the Crafting Bench
  hide_local_mark = false,   -- no yellow (!) on mod cards not from the Workshop
  hud_key = 'f1',            -- toggles the game's photo mode ('' = off)
  inv_first = true,          -- new items fill the inventory before the hotbar
  auto_refill = true,        -- a used-up hotbar slot is refilled from the inventory
}

-- the game's own photo mode (the /photo dev command): hides the HUD, cursor,
-- notifications, tooltips and the frog
local PHOTO_MENUS = { 'menu', 'utility', 'gui_tl', 'gui_tr', 'library' }
local function setPhotoMode(on)
  local p = game.g.player
  game.g.dev_photo_mode = on
  if not p then return end
  for _, name in ipairs(PHOTO_MENUS) do
    local m = p[name]
    if m then
      if on then m:close() else m:open() end
    end
  end
end

-- menu centring: the Settings, Controls, Accessibility, Achievements and
-- Modding menus (title screen and pause) all share Settings' top edge and grow
-- downward, each centred on its own panel. A panel is a sp_tooltip slice of
-- width W drawn at mx + 1, so it shows W + 3 wide; Settings places itself with
-- W + 5, the others with W, which left them 2-3 px right of centre.
local TITLE_W = 140          -- the sp_button_name title banner
local function baseMenuY()
  local s = game.g.controller and game.g.controller.props.settings
  return s and s.rel_y
end
local function centredX(w) return math.floor((game.g.game_width - (w + 5)) / 2) end
local function titleX(w) return math.floor((w + 5 - TITLE_W) / 2) end   -- banner left, from mx
-- the banner and the wide buttons land on exactly the same screen x as
-- Settings' own (banner at its mx + 25, buttons at mx + 20), so nothing shifts
-- by a rounding pixel between menus
local function settingsX()
  local s = game.g.controller and game.g.controller.props.settings
  return s and s.rel_x
end
local function bannerOff(rel_x, w)
  local sx = settingsX()
  if sx then return sx + 25 - rel_x end
  return titleX(w)
end
local function buttonOff(rel_x, w)
  local sx = settingsX()
  if sx then return sx + 20 - rel_x end
  return math.floor((w - 145) / 2)
end

----------------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------------

local function save()
  mod.save(binds, DATA_FILE)
end

local function keyLabel(k)
  if k == nil or k == '' then return '-' end
  if k == 'mouse2' then return 'R CLICK' end
  if k:find('mouse') == 1 then return 'MOUSE' .. k:sub(6) end
  local loc = game.g.locale and game.g.locale['ui_label_key_' .. k:lower()]
  if loc then return loc end
  if k == 'backspace' then return 'BCKSPCE' end
  return k:upper()
end

local function primaryOf(action)
  local cfgv = game.g.input and game.g.input.config[action]
  return cfgv and cfgv[1] or ''
end

-- the Tongue's main bind (binds.TONGUE is its second one)
local function tongueMain()
  return binds.TONGUE_MAIN or TONGUE_DEFAULT
end

-- Quickstack's main bind: until set, it follows Set Target Menu's key (the
-- game does both on that key)
local function qstackMain()
  return binds.QSTACK_MAIN or primaryOf('TARGET')
end

local function bindOf(act)
  if act == 'TONGUE_MAIN' then return tongueMain() end
  if act == 'QSTACK_MAIN' then return qstackMain() end
  if act == 'PHOTO' then return core_cfg.hud_key end   -- Photo Mode is Core's setting
  return binds[act]
end

-- Set Target Menu and Quickstack may share keys (the game's own default)
local SHARE = { TARGET = { QSTACK = true, QSTACK_MAIN = true }, QSTACK = { TARGET = true }, QSTACK_MAIN = { TARGET = true } }
local function inUse(k, except)
  local ok = SHARE[except or ''] or {}
  for _, a in ipairs(ACTIONS) do
    local act = a[1]
    if primaryOf(act) == k and not ok[act] then return act end
    if act ~= except and binds[act] == k and not ok[act] then return act end
  end
  for _, act in ipairs({ 'TONGUE_MAIN', 'TONGUE', 'PHOTO', 'QSTACK_MAIN', 'QSTACK' }) do
    if act ~= except and bindOf(act) == k and not ok[act] then return act end
  end
  return nil
end

local function isTongueKey(k)
  return k ~= nil and (k == tongueMain() or k == binds.TONGUE)
end

-- eat, with the same rules the game's right click uses
local function doEat()
  local p = game.g.player
  if game.g.game_state ~= 'GAME' or not p or game.g.cutscene or game.g.paused then return end
  if game.g.highlighted_menu ~= nil or game.g.book ~= nil then return end
  if p.props.nom == false and p.props.can_nom and not p.props.sleeping then
    p:call('eat')
  end
end

-- right click only eats while Tongue is still bound to it
local function wrapEat()
  local p = game.g.player
  local sc = p and p.scripts
  if not sc or not sc.eat or sc.mb_eat_wrapped then return end
  local orig_eat = sc.eat
  sc.eat = function(...)
    if block_rclick_eat then return nil end
    return orig_eat(...)
  end
  sc.mb_eat_wrapped = true
end

local function inside(mx, my, x, y, w, h)
  return mx >= x and mx < x + w and my >= y and my < y + h
end

-- the engine clicks whatever UI/menu/object is highlighted right after the game's
-- mouse event, so swallowing the event isn't enough: clear the highlights too
local function blockEngineClick()
  tn.highlighted.ui = nil
  tn.highlighted.menu = nil
  tn.highlighted.obj = nil
end

local function tryBind(token)
  local act = binding
  if not act then return end
  if act == 'PHOTO' then
    -- Core's setting, saved with Core's other settings ('' = no key)
    if token ~= nil and inUse(token, act) then
      flash[act] = 0.6
      binding = nil
      return
    end
    core_cfg.hud_key = token or ''
    local out = {}
    for k, v in pairs(core_cfg) do out[k] = v end
    mod.save(out, CORE_SETTINGS_FILE)
    binding = nil
    return
  end
  if token == nil then
    binds[act] = nil         -- TONGUE_MAIN: back to right click; QSTACK_MAIN: follows Set Target Menu again
  else
    local used = inUse(token, act)
    if used then
      flash[act] = 0.6
      if used ~= act then flash[used] = 0.6 end
      binding = nil
      return
    end
    binds[act] = token
  end
  binding = nil
  save()
end

----------------------------------------------------------------------------
-- input patch: secondary binds count as "held"
----------------------------------------------------------------------------

local orig_held = nil

local function patchInput()
  orig_held = tn.class.input.held
  tn.class.input.held = function(self, key)
    -- a gamepad action on a trigger (e.g. Snap/Transfer bound to RT): the game
    -- asks isGamepadDown, which only takes buttons (crashed); triggers are axes
    if self.mode == 2 and self.config[key] then
      local map = self.config[key][2]
      if map == 'triggerleft' or map == 'triggerright' then
        return game.g.joystick ~= nil and game.g.joystick:getGamepadAxis(map) > 0.3
      end
    end
    if orig_held(self, key) then return true end
    if self.mode == 1 and self == game.g.input then
      local k = binds[key]
      if k and k ~= '' then
        if k:find('mouse') == 1 then
          return love.mouse.isDown(tonumber(k:sub(6)) or 0)
        end
        local ok, down = pcall(love.keyboard.isDown, k)
        return ok and down
      end
    end
    return false
  end
end

local function patchEvents()
  -- keys
  local orig_key = game.event.key
  game.event.key = function(k, s, r)
    PAD.keyboard()
    if binding then
      if k == 'escape' then
        binding = nil
      elseif k == 'delete' or k == 'backspace' then
        tryBind(nil)
      elseif RESERVED[k] then
        flash[binding] = 0.6
        binding = nil
      else
        tryBind(k)
      end
      return nil
    end
    if settingsEscape(k) then return nil end
    -- some game code compares the pressed key against the main bind directly
    -- (the books do), so a second bind is passed on as that action's main key.
    -- Never while rebinding keys, typing, or on the title screen.
    local typing = (game.g.console or '') ~= '' or game.g.remap ~= nil or game.g.game_state ~= 'GAME'
      or (game.g.highlighted_menu and game.g.highlighted_menu.inst
          and (game.g.highlighted_menu.inst.oid == 'sign2' or game.g.highlighted_menu.inst.oid == 'postit'))
    -- Hide HUD key toggles photo mode; Esc also leaves it
    if not typing then
      if game.g.dev_photo_mode and k == 'escape' then
        setPhotoMode(false)
        return nil
      end
      if pauseEscape() then return nil end
      if core_cfg.hud_key ~= '' and k == core_cfg.hud_key and not game.g.paused then
        setPhotoMode(not game.g.dev_photo_mode)
        return nil
      end
    end
    if not typing and CTRL.isQuickstack(k) then CTRL.quickstack() end
    if not typing and isTongueKey(k) then
      doEat()
      return nil
    end
    if not typing then
      for _, a in ipairs(ACTIONS) do
        if binds[a[1]] == k then
          local p = primaryOf(a[1])
          local is_primary = false
          for _, b in ipairs(ACTIONS) do
            if primaryOf(b[1]) == k then is_primary = true end
          end
          if p ~= '' and not is_primary then
            return CTRL.gameKey(orig_key, p, s, r)
          end
        end
      end
    end
    return CTRL.gameKey(orig_key, k, s, r)
  end

  -- mouse
  local orig_mouse = game.event.mouse
  game.event.mouse = function(mtype, x, y, btn, ...)
    if mtype == 'pressed' then PAD.keyboard() end
    if menuMouse(mtype, btn) then return nil end
    -- paused (pause menu and its windows): no clicks on the world; the
    -- engine still clicks the menus' buttons after this
    if mtype == 'pressed' and worldBlocked() then
      tn.highlighted.obj = nil
      return nil
    end
    -- Tongue on a mouse button
    if btn and btn >= 2 and mtype == 'pressed' and game.g.game_state == 'GAME' then
      local token = 'mouse' .. tostring(btn)
      if btn >= 3 and core_cfg.hud_key == token then
        setPhotoMode(not game.g.dev_photo_mode)
        return nil
      end
      if btn >= 3 and CTRL.isQuickstack(token) then
        CTRL.quickstack()
        return nil
      end
      if btn >= 3 and isTongueKey(token) then
        doEat()
        return nil
      end
      if btn == 2 and not isTongueKey('mouse2') then
        wrapEat()
        block_rclick_eat = true
        local ok, res = pcall(orig_mouse, mtype, x, y, btn, ...)
        block_rclick_eat = false
        if not ok then error(res, 0) end
        return res
      end
    end
    -- extra mouse buttons bound to an action behave like that action's key
    if btn and btn >= 3 then
      local token = 'mouse' .. tostring(btn)
      for _, a in ipairs(ACTIONS) do
        if binds[a[1]] == token then
          if mtype == 'pressed' then
            local p = primaryOf(a[1])
            if p ~= '' then game.event.key(p, p, false) end
          end
          return nil
        end
      end
    end
    return orig_mouse(mtype, x, y, btn, ...)
  end
end

----------------------------------------------------------------------------
-- second column in the game's Controls menu
----------------------------------------------------------------------------

-- every Settings tab and the Controls window share one panel size (her rule,
-- 2026-12-12): 250 wide (the key columns end at 247) and 202 tall (the General tab)
local MENU_W = 250           -- vanilla panel is 185 wide
local STD_H = 218            -- was 202; grew one row for Photo Mode in Controls
-- the Settings tab column sits inside the panel, on its left: the panel is
-- drawn TABW wider to the left, the contents stay where they were
local TABW = 26
local COL2 = 60              -- second column sits this far right of the first
local MENU_SLOTS = {
  { 'UP', 134, 5, 's' }, { 'DOWN', 147, 5, 's' }, { 'LEFT', 160, 5, 's' }, { 'RIGHT', 173, 5, 's' },
  { 'INVENTORY', 134, 29, 'd' }, { 'TARGET', 134, 47, 'd' },
  { 'BOOK1', 134, 65, 's' }, { 'BOOK2', 147, 65, 's' }, { 'BOOK3', 160, 65, 's' }, { 'BOOK4', 173, 65, 's' },
  { 'ESCAPE', 134, 89, 'd' }, { 'SHIFT', 134, 107, 'd' }, { 'TRASH', 134, 125, 'd' }, { 'RESPAWN', 134, 143, 'd' },
  { 'SPACE', 134, 161, 'd' }, { 'TONGUE', 134, 179, 'd' },
  -- the Tongue's main bind lives in the first column (5th field: first column)
  { 'TONGUE_MAIN', 134, 179, 'd', true },
  -- Core's Photo Mode key: first column only
  { 'PHOTO', 134, 197, 'd', true },
  -- Core's Quickstack: both columns
  { 'QSTACK', 134, 0, 'd' },
  { 'QSTACK_MAIN', 134, 0, 'd', true },
}

-- Controls subtabs along the top (her layout, 2026-12-12). Rows are placed per
-- subtab; the game's own key buttons of other subtabs are hidden. y = the row's
-- key buttons; its label is 1 lower, its divider 2 higher, deco icons 14 lower.
CTRL = {
  TAB_Y = 5, TOP = 30,
  ROWS = {
    movement = { label = 'ui_control_label1', h = 24, acts = { 'UP', 'DOWN', 'LEFT', 'RIGHT' }, deco = 1 },
    inventory = { label = 'ui_control_label2', acts = { 'INVENTORY' } },
    target = { label = 'ui_control_label3', acts = { 'TARGET' } },
    quickstack = { label = 'mudcow_qstack_label', acts = { 'QSTACK', 'QSTACK_MAIN' } },
    books = { label = 'ui_control_label4', h = 24, acts = { 'BOOK1', 'BOOK2', 'BOOK3', 'BOOK4' }, deco = 2 },
    escape = { label = 'ui_control_label5', acts = { 'ESCAPE' } },
    shift = { label = 'ui_control_label6', acts = { 'SHIFT' } },
    trash = { label = 'ui_control_label7', acts = { 'TRASH' } },
    respawn = { label = 'control_map_respawn', acts = { 'RESPAWN' } },
    ribbit = { label = 'Ribbit', acts = { 'SPACE' } },
    tongue = { label = 'Tongue', acts = { 'TONGUE', 'TONGUE_MAIN' } },
    photo = { label = 'mudcow_photo_label', acts = { 'PHOTO' } },
  },
  TABS = {
    { id = 'general', title = 'General', icon = 'sp_mudcow_ctrltab_general', rows = { 'books', 'escape', 'photo' } },
    { id = 'gameplay', title = 'Gameplay', icon = 'sp_mudcow_ctrltab_gameplay', rows = { 'movement', 'ribbit', 'tongue', 'respawn' } },
    { id = 'inventory', title = 'Inventory', icon = 'sp_mudcow_ctrltab_inventory', rows = { 'inventory', 'target', 'quickstack', 'shift', 'trash' } },
  },
  tab = 'general',
  rowY = {},          -- [action] = y of its key buttons on the current subtab
  layout = {},        -- { def, y } of the current subtab
  buttons = {},       -- the subtab buttons in the Controls window
  orig = nil,         -- the game's key buttons' own y, while we move them
}
function CTRL.relayout()
  CTRL.rowY, CTRL.layout = {}, {}
  local tab = CTRL.TABS[1]
  for _, t in ipairs(CTRL.TABS) do if t.id == CTRL.tab then tab = t end end
  local y = CTRL.TOP
  for _, id in ipairs(tab.rows) do
    local def = CTRL.ROWS[id]
    table.insert(CTRL.layout, { def = def, y = y })
    for _, a in ipairs(def.acts) do CTRL.rowY[a] = y end
    y = y + (def.h or 18)
  end
end
CTRL.relayout()

-- Quickstack: the game quick-stores into crates nearby when Set Target Menu is
-- pressed with nothing under the mouse. That call is blocked while the game
-- handles a key, and Quickstack's own key does it instead (same rule: nothing
-- hovered), so the two can have different keys or share one.
function CTRL.isQuickstack(k)
  return k ~= nil and k ~= '' and (k == qstackMain() or k == binds.QSTACK)
end
function CTRL.gameKey(fn, ...)
  CTRL.block_qs = true
  local ok, res = pcall(fn, ...)
  CTRL.block_qs = false
  if not ok then error(res, 0) end
  return res
end
function CTRL.quickstack()
  local store = CTRL.quickStore
  if not store or game.g.game_state ~= 'GAME' or game.g.paused or not game.g.player then return end
  if game.g.highlighted_menu ~= nil or game.g.highlighted_ui ~= nil then return end
  tn.util.withObjs(function(crate)
    if (crate.oid:find('crate') == 1 or crate.oid:find('box') == 1 or (crate.oid == 'dreamcrate' and crate.props.connected))
    and tn.util.distance(game.g.player.x, game.g.player.y, crate.x, crate.y) <= 96 then
      store(crate)
    end
  end)
end
function CTRL.patchQuickStore()
  if CTRL.quickStore or not (game.ui and game.ui.quickStore) then return end
  CTRL.quickStore = game.ui.quickStore
  game.ui.quickStore = function(...)
    if CTRL.block_qs then return nil end
    return CTRL.quickStore(...)
  end
end
local EXTRA_H = 36           -- two new rows: Ribbit + Tongue
local menu_mx, menu_my = nil, nil
local menu_layout = nil      -- 'wide' or 'vanilla'

local function controlsMenu()
  return game.g.controller and game.g.controller.props and game.g.controller.props.controls
end

-- our Keybinds layout shows in gamepad mode too (her call, 2026-12-12; the
-- game showed its own gamepad picture)
local function keyboardMode()
  return true
end

local ARROWS = { up = true, down = true, left = true, right = true }
-- mouse buttons show as icons (16 x 16 frames from mudcow_icons.png rows 3-4, art in
-- the middle so it fits the small one-letter slot). Buttons 6 and up: a general mouse icon with the number beside it,
-- in a long slot.
local MOUSE_ICON = { mouse1 = 'sp_mudcow_mouse_left', mouse2 = 'sp_mudcow_mouse_right', mouse3 = 'sp_mudcow_mouse_middle',
  mouse4 = 'sp_mudcow_mouse_4', mouse5 = 'sp_mudcow_mouse_5' }
local MOUSE_ANY = 'sp_mudcow_mouse_any'

-- like the game's own buttons: 'd' slots are small (right-aligned) for a single
-- character or arrow key, and long for anything else; empty ones match column one
local function slotSize(slot)
  if slot[4] ~= 'd' then return slot[4] end
  local k = bindOf(slot[1])
  -- an empty second slot takes the shape of the first column's button
  if (k == nil or k == '') and not slot[5] then
    if slot[1] == 'TONGUE' then k = tongueMain()
    elseif slot[1] == 'QSTACK' then k = qstackMain()
    else k = primaryOf(slot[1]) end
  end
  if k == nil or k == '' or #k == 1 or ARROWS[k] or MOUSE_ICON[k] then return 's' end
  return 'l'
end

local function slotRect(slot)
  local ry = CTRL.rowY[slot[1]]
  if not ry then return nil end   -- not on this subtab
  local size = slotSize(slot)
  local x = slot[2]
  if slot[4] == 'd' and size == 's' then x = 173 end
  local w = size == 's' and 13 or 52
  return menu_mx + x + (slot[5] and 0 or COL2), menu_my + ry, w, 15
end

local function slotAt(mx, my)
  if not menu_mx then return nil end
  for _, slot in ipairs(MENU_SLOTS) do
    local x, y, w, h = slotRect(slot)
    if x and inside(mx, my, x, y, w, h) then return slot end
  end
  return nil
end

-- her art (mudcow_glyphs.png row 6) sits at x 3..13, y 1..13 of each 16 x 16
-- frame: in a 13 x 15 slot the frame goes at (-2, 0). Hovered: her outline
-- (the _hover sprite) drawn over it.
local function drawGlyph(spr, x, y, hover)
  tn.draw.sprite(spr, 1, x, y)
  if hover and tn.internals.sprites[spr .. '_hover'] then tn.draw.sprite(spr .. '_hover', 1, x, y) end
end
local function drawMouseIcon(k, x, y, w, h, hover)
  k = k or ''
  local spr = MOUSE_ICON[k]
  if spr and tn.internals.sprites[spr] then
    drawGlyph(spr, x + math.floor((w - 16) / 2), y + math.ceil((h - 16) / 2), hover)
    return true
  end
  local n = k:match('^mouse(%d+)$')
  local any = tn.internals.sprites[MOUSE_ANY]
  if not n or not any then return false end
  -- icon art is 9 wide (x 3..11 of its frame), then the number
  local font = tn.internals.font_char_active
  local tw = (font and font.getWidth) and font:getWidth(n) or #n * 6
  local start = x + math.floor((w - (9 + 2 + tw)) / 2)
  drawGlyph(MOUSE_ANY, start - 3, y + math.ceil((h - 16) / 2), hover)
  tn.draw.text(n, start + 11, y + 1)
  return true
end

local function shortLabel(k)
  if k == nil or k == '' then return '' end
  if k:find('mouse') == 1 then return 'M' .. k:sub(6) end
  if #k == 1 then return k:upper() end
  return keyLabel(k):sub(1, 1)
end

local function drawSecondColumn()
  local mx, my = game.g.mouse.x, game.g.mouse.y
  for _, slot in ipairs(MENU_SLOTS) do
    local act = slot[1]
    local x, y, w = slotRect(slot)
    if x then
    local size = slotSize(slot)
    local spr = size == 's' and 'sp_button_controls_s' or 'sp_button_controls_l'
    local frame = 1
    if inside(mx, my, x, y, w, 15) then frame = 2 end
    if binding == act then frame = 3 end
    if flash[act] and flash[act] > 0 then frame = 4 end
    local k = bindOf(act)
    -- a mouse button's glyph replaces the slot (her rule); waiting / error states
    -- still show the slot
    local glyph = binding ~= act and frame ~= 4 and k ~= nil and (MOUSE_ICON[k] or k:match('^mouse%d+$'))
    if glyph then
      drawMouseIcon(k, x, y, w, 15, frame == 2)
    else
      tn.draw.sprite(spr, frame, x, y)
    end
    if binding ~= act and not glyph then
      if k == 'up' or k == 'down' or k == 'left' or k == 'right' then
        tn.draw.sprite('sp_keybind_' .. k, 1, x + 4, y + 5)
      elseif k and drawMouseIcon(k, x, y, w, 15, frame == 2) then
        -- drawn
      elseif k then
        local txt = size == 's' and shortLabel(k) or keyLabel(k)
        tn.draw.text(txt, x, y + 1, nil, nil, w + 1, 'center')
      end
    end
    end
  end
end

local function drawWideBackground(menu, mx, my)
  local L = game.g.locale
  local grey = game.g.colors.font_lbgrey
  tn.draw.sprite('sp_book_overlay', tn.util.ternary(game.g.game_state == 'HOME', 2, 1), 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
  local titlex = bannerOff(menu.rel_x, MENU_W)
  tn.draw.sprite('sp_button_name', 1, mx + titlex, my - 18)
  local banner = (L['mudcow_set_controls'] or 'Controls') .. ' ' .. (L['ui_menu_settings'] or 'Settings')
  tn.draw.text(banner, mx + titlex - 5, my - 17, nil, nil, 150, 'center')
  tn.draw.slice('sp_tooltip', 2, mx + 1 - TABW, my, MENU_W + TABW, STD_H)
  tn.draw.sprite('sp_settings_divider', 1, mx + 2, my + 4, 0, 1, STD_H - 8)
  -- on a gamepad the Settings tabs and the subtab buttons are hidden from the
  -- d-pad (bumpers / triggers switch them): draw them here
  if game.g.gamepad and CTRL.allTabs then
    for i, t in ipairs(CTRL.allTabs()) do
      local x, y = mx + 5 - TABW, my + 4 + (i - 1) * 22
      tn.draw.sprite('sp_mudcow_maintab', t.id == 'controls' and 3 or 1, x, y)
      local spr = t.icon
      if spr and not tn.internals.sprites[spr] then spr = 'sp_' .. spr .. '_item' end
      if spr and tn.internals.sprites[spr] then tn.draw.sprite(spr, 1, x + 2, y + 2) end
    end
  end
  if game.g.gamepad then
    for i, t in ipairs(CTRL.TABS) do
      local x, y = mx + 8 + (i - 1) * 22, my + CTRL.TAB_Y
      tn.draw.sprite('sp_mudcow_subslot', CTRL.tab == t.id and 3 or 1, x, y)
      if tn.internals.sprites[t.icon] then tn.draw.sprite(t.icon, 1, x + 2, y + 2) end
    end
  end
  -- under the subtab buttons, then the current subtab's rows
  tn.draw.sprite('sp_settings_divider', 1, mx + 5, my + CTRL.TOP - 4, 0, MENU_W - 5, 1)
  for i, e in ipairs(CTRL.layout) do
    local ry = my + e.y
    tn.draw.text(L[e.def.label] or e.def.label, mx + 8, ry + 1, grey)
    if i > 1 then
      tn.draw.sprite('sp_settings_divider', 1, mx + 5, ry - 2, 0, MENU_W - 5, 1)
    end
    if e.def.deco then
      tn.draw.sprite('sp_controls_key', e.def.deco, mx + 135, ry + 14)
      tn.draw.sprite('sp_controls_key', e.def.deco, mx + 135 + COL2, ry + 14)
    end
  end
  -- faint line between the two columns
  tn.draw.sprite('sp_settings_divider', 1, mx + 190, my + CTRL.TOP - 1, 0, 1, STD_H - CTRL.TOP - 3)
end

-- size a game rebind button to its key: small for one character or an arrow
local function fitRemap(r)
  if not (r and r.props and r.props.dynamic and r.reposition) then return end
  local k = primaryOf(r.props.remap)
  local small = #k == 1 or ARROWS[k] == true
  local spr = small and 'sp_button_controls_s' or 'sp_button_controls_l'
  local sp = tn.internals.sprites[spr]
  if not sp then return end
  r.sprite_id = spr
  r.bbox.r = sp.width - 1
  r.bbox.b = sp.height - 1
  r.props.width = small and 14 or 53
  r:reposition(small and 173 or 134, r.oy)
end

local function patchControlsMenu()
  local cm = controlsMenu()
  if not cm or cm.mb_dual_patched then return end
  cm.mb_dual_patched = true

  -- vanilla bug fix: Reset Mappings changed the binds but never saved them
  if cm.reset and cm.reset.scripts and cm.reset.scripts.click then
    local orig_click = cm.reset.scripts.click
    cm.reset.scripts.click = function(...)
      local res = orig_click(...)
      game.world.saveSettings()
      binds.TONGUE_MAIN = nil          -- Tongue back to right click too
      binds.QSTACK_MAIN = nil          -- Quickstack follows Set Target Menu again
      save()
      return res
    end
  end
  -- Ribbit uses the game's own rebind button (the game resets it with the rest)
  if game.class.ui_remap and not cm.mb_ribbit then
    cm.mb_ribbit = game.class.ui_remap:new(134, 161, cm, 'sp_button_controls_l', 'remap_space', true, 'space')
  end
  -- the game only sizes its resizable buttons after a rebind or reset (Respawn
  -- starts long even though its key is R), so size them all to their key now
  for _, r in ipairs(game.g.remaps or {}) do fitRemap(r) end
  local orig_draw = cm.scripts.draw
  cm.scripts.draw = function(menu, mx, my, bg)
    if not keyboardMode() then
      menu_mx = nil
      return orig_draw(menu, mx, my, bg)
    end
    menu_mx, menu_my = mx, my
    local input = game.g.input
    if bg == true then
      -- the game's key buttons (drawn between these two calls) show
      -- input:value(), which follows the input mode: keyboard keys while this
      -- window draws, even in gamepad mode
      if input then CTRL.draw_mode = input.mode; input.mode = 1 end
      drawWideBackground(menu, mx, my)
    else
      drawSecondColumn()
      if input and CTRL.draw_mode then input.mode = CTRL.draw_mode; CTRL.draw_mode = nil end
    end
  end
end

-- the subtab buttons (made once), and the game's key buttons placed for the
-- current subtab (the others hidden); in the game's own layout, put back
function CTRL.apply(cm, wide)
  if #CTRL.buttons == 0 and game.class.ui_button and tn.internals.sprites['sp_mudcow_subslot'] then
    for i, t in ipairs(CTRL.TABS) do
      local b = game.class.ui_button:new(8 + (i - 1) * 22, CTRL.TAB_Y, 'sp_mudcow_subslot', cm, 'mudcow_ctrl_tab')
      b.scripts.draw = function(self, x, y)
        local frame = (CTRL.tab == t.id) and 3 or (tn.highlighted.ui == self.id and 2 or 1)
        tn.draw.sprite('sp_mudcow_subslot', frame, x, y)
        if tn.internals.sprites[t.icon] then tn.draw.sprite(t.icon, 1, x + 2, y + 2) end
      end
      b.scripts.click = function()
        game.g.audio:call('play', 'click')
        binding = nil
        for _, r in ipairs(game.g.remaps or {}) do r.props.remapping = false end
        game.g.remap = nil
        CTRL.tab = t.id
        CTRL.relayout()
      end
      b.scripts.tooltip = function()
        return { title = (game.g.locale and game.g.locale['mudcow_ctrl_' .. t.id]) or t.title, desc = '', key = 'ctrl' .. t.id }
      end
      table.insert(CTRL.buttons, b)
    end
  end
  -- on a gamepad the subtab buttons aren't d-pad targets (LT / RT switch them;
  -- drawn by drawWideBackground instead)
  for _, b in ipairs(CTRL.buttons) do b.visible = wide and not game.g.gamepad end
  if wide and cm.reset then cm.reset.visible = true end
  if wide then
    CTRL.orig = CTRL.orig or {}
    for _, r in ipairs(game.g.remaps or {}) do
      if CTRL.orig[r] == nil then CTRL.orig[r] = r.oy end
      local y = CTRL.rowY[r.props.remap]
      r.visible = y ~= nil
      if y and r.oy ~= y and r.reposition then r:reposition(r.ox, y) end
    end
  elseif CTRL.orig then
    for r, oy in pairs(CTRL.orig) do
      if r.reposition then r:reposition(r.ox, oy) end
      -- the game shows its own key buttons except on a gamepad; Ribbit is ours
      r.visible = game.g.gamepad ~= true and r ~= cm.mb_ribbit
    end
    CTRL.orig = nil
  end
  if not wide and cm.mb_ribbit then cm.mb_ribbit.visible = false end
end

-- keep the widened menu centred and its bottom buttons centred under it
local function layoutControlsMenu()
  local cm = controlsMenu()
  if not cm then return end
  local want = keyboardMode() and 'wide' or 'vanilla'
  CTRL.apply(cm, want == 'wide')
  local by = baseMenuY()
  if want == 'wide' then
    local rx = centredX(MENU_W + TABW) + TABW
    local ry = by or math.floor((game.g.game_height - (200 + EXTRA_H)) / 2)
    if cm.rel_x ~= rx or cm.rel_y ~= ry then cm:relative(rx, ry) end
  elseif menu_layout == 'vanilla' and by and cm.rel_y ~= by then
    cm:relative(cm.rel_x, by)   -- gamepad layout: the game's width, Settings' top
  end
  if menu_layout ~= want then
    if want == 'vanilla' and menu_layout == 'wide' then
      -- same position the game itself uses for each mode
      local w = game.g.gamepad == true and 305 or 190
      local h = game.g.gamepad == true and 190 or 200
      cm:relative(math.floor((game.g.game_width - w) / 2), by or math.floor((game.g.game_height - h) / 2))
    end
    menu_layout = want
  end
  -- bottom buttons: same screen x as Settings' buttons (checked every step,
  -- since the menu moves on resize)
  -- no Use Gamepad button: the input mode switches by itself (PAD)
  if cm.input then cm.input.visible = false end
  if want == 'wide' then
    local bx = buttonOff(cm.rel_x, MENU_W)
    for name, y in pairs({ reset = STD_H + 7, back = STD_H + 28 }) do
      local b = cm[name]
      if b and b.reposition and (b.ox ~= bx or b.oy ~= y) then b:reposition(bx, y) end
    end
  end
end

menuMouse = function(mtype, btn)
  local cm = controlsMenu()
  if not cm or not cm.is_open or not keyboardMode() or not menu_mx then return false end
  if mtype ~= 'pressed' then return false end
  -- right click while rebinding the Tongue binds right click
  if btn == 2 and (binding == 'TONGUE' or binding == 'TONGUE_MAIN') then
    blockEngineClick()
    tryBind('mouse2')
    return true
  end
  -- an extra mouse button while rebinding binds it, even over the slot itself
  if binding and btn >= 3 then
    blockEngineClick()
    tryBind('mouse' .. tostring(btn))
    return true
  end
  local slot = slotAt(game.g.mouse.x, game.g.mouse.y)
  if slot then
    blockEngineClick()
    -- cancel any vanilla rebind in progress
    if game.g.remaps then
      for r = 1, #game.g.remaps do game.g.remaps[r].props.remapping = false end
    end
    game.g.remap = nil
    if btn == 1 then
      binding = slot[1]
    elseif btn == 2 then
      binding = slot[1]
      tryBind(nil)
    end
    return true
  end
  binding = nil   -- any other click cancels a rebind in progress
  return false
end

----------------------------------------------------------------------------
-- Mudcow mod settings (wrench beside the tick and cross in the Modding menu)
--
-- Other mods register with:
--   game.g.mudcow.settings[mod_folder_id] = {
--     title = 'Shown title', cfg = <their live settings table>,
--     file = 'mudcow_settings_<id>.json',
--     items = { { key=, label=, type='toggle'|'number'|'key', min=, max=, step=,
--                 group=, restart= } },
--     changed = function(key) end   -- optional
--   }
----------------------------------------------------------------------------

local function registry()
  game.g.mudcow = game.g.mudcow or {}
  game.g.mudcow.settings = game.g.mudcow.settings or {}
  return game.g.mudcow.settings
end

-- a mod's wrench window rows: items with a tab show in the Settings tabs instead
local function panelItems(entry)
  local out = {}
  for _, it in ipairs(entry.items or {}) do if not it.tab then table.insert(out, it) end end
  return out
end
local last_reg_count = -1

local function regCount()
  local n = 0
  for _ in pairs(registry()) do n = n + 1 end
  return n
end

local function saveEntry(entry)
  local out = {}
  for _, it in ipairs(entry.items) do out[it.key] = entry.cfg[it.key] end
  mod.save(out, entry.file)
end

-- restart note: mods ticked / unticked since the game started, or a setting
-- marked restart = true changed from its value at the first change
local boot_active = nil      -- [mod id] = active when Core loaded

local function snapshotMods()
  boot_active = {}
  for _, m in ipairs(game.g.mods or {}) do boot_active[m.id] = m.active == true end
end

local function snapshotRestartItems(entry)
  entry._boot = entry._boot or {}
  for _, it in ipairs(entry.items) do
    if it.restart and entry._boot[it.key] == nil then entry._boot[it.key] = { v = entry.cfg[it.key] } end
  end
end

local function entryNeedsRestart(entry)
  if not entry._boot then return false end
  for key, b in pairs(entry._boot) do
    if b.v ~= entry.cfg[key] then return true end
  end
  return false
end

local function restartNeeded()
  if boot_active then
    for _, m in ipairs(game.g.mods or {}) do
      if (boot_active[m.id] or false) ~= (m.active == true) then return true end
    end
  end
  for _, entry in pairs(registry()) do
    if entryNeedsRestart(entry) then return true end
  end
  return false
end

-- orange "!" (the game's own) and the note in the warning colour
local function drawRestartNote(x, y)
  local L = game.g.locale
  tn.draw.sprite('sp_book_pingy3', 1, x, y + 1)
  tn.draw.text(L['mudcow_restart_note'] or 'Restart the game to apply mod changes.', x + 10, y,
    game.g.colors.font_temperature or game.g.colors.font_white)
end

local function setValue(entry, key, value)
  snapshotRestartItems(entry)
  -- toggles sharing a group work like radio buttons: one is always on
  for _, it in ipairs(entry.items) do
    if it.key == key and it.group then
      if value ~= true then return end
      for _, other in ipairs(entry.items) do
        if other.group == it.group and other.key ~= key then entry.cfg[other.key] = false end
      end
    end
  end
  entry.cfg[key] = value
  saveEntry(entry)
  if entry.changed then entry.changed(key) end
end

-- widen the Modding menu and its mod cards so a settings button fits beside
-- the tick and cross
local MOD_EXTRA = 26                 -- extra width added to the panel and cards
local MOD_PANEL_W = 210 + MOD_EXTRA
local MOD_CARD_W = 202 + MOD_EXTRA
local card_quads = nil

local function cardQuads()
  if card_quads then return card_quads end
  local spr = tn.internals.sprites['sp_ui_mod']
  if not spr or not spr.frames then return nil end
  card_quads = { texture = spr.texture }
  for f, q in ipairs(spr.frames) do
    local x, y, w, h = q:getViewport()
    card_quads[f] = {
      left = love.graphics.newQuad(x, y, 150, h, spr.texture),
      fill = love.graphics.newQuad(x + 149, y, 1, h, spr.texture),
      right = love.graphics.newQuad(x + 150, y, w - 150, h, spr.texture),
    }
  end
  return card_quads
end

-- same as the game's mod card, just wider
local function drawCard(row)
  local info = row.props.mod
  if not info.valid then tn.draw.alpha(0.9) end
  local sx = math.floor(row.x - tn.internals.view.draw_x) + (row.voffset_x or 0)
  local sy = math.floor(row.y - tn.internals.view.draw_y) + (row.voffset_y or 0)
  local q = cardQuads()
  local f = (tn.highlighted.ui == row.id) and 2 or 1
  if q and q[f] then
    love.graphics.draw(q.texture, q[f].left, sx, sy)
    love.graphics.draw(q.texture, q[f].fill, sx + 150, sy, 0, MOD_EXTRA, 1)
    love.graphics.draw(q.texture, q[f].right, sx + 150 + MOD_EXTRA, sy)
  else
    row:drawself()
  end
  tn.draw.text(info.title, sx + 26, sy + 3)
  tn.draw.text(info.author, sx + 26, sy + 13, game.g.colors.font_lbgrey)
  if not info.workshop and not core_cfg.hide_local_mark then
    tn.draw.sprite('sp_book_pingy3', 1, sx + 146, sy + 10)
  end
  if info.icon then love.graphics.draw(info.icon, sx + 6, sy + 6) end
  tn.draw.alpha(1)
end

local function modPanelPos()
  local scroll_height = tn.util.ternary(game.g.steamdeck, 95, 155)
  return centredX(MOD_PANEL_W), baseMenuY() or math.floor((game.g.game_height - (scroll_height + 100)) / 2)
end

-- Accessibility and Achievements: panel slice widths as the game draws them
local VANILLA_PANELS = { a11y = 242, achievements = 278 }

-- the game draws their title banner centred on W, not on the panel (W + 5):
-- move just the banner and its text onto Settings' banner while their own draw runs
local function patchMenuTitle(menu, w)
  if menu.mudcow_title_patched then return end
  menu.mudcow_title_patched = true
  local orig = menu.scripts.draw
  menu.scripts.draw = function(m, mx, my, bg)
    local dx = bannerOff(m.rel_x, w) - math.floor((w - TITLE_W) / 2)
    if bg ~= true or dx == 0 then return orig(m, mx, my, bg) end
    local spr, txt = tn.draw.sprite, tn.draw.text
    tn.draw.sprite = function(id, f, x, y, ...)
      if id == 'sp_button_name' and y == my - 18 then x = x + dx end
      return spr(id, f, x, y, ...)
    end
    tn.draw.text = function(t, x, y, ...)
      if y == my - 17 then x = x + dx end
      return txt(t, x, y, ...)
    end
    local ok, res = pcall(orig, m, mx, my, bg)
    tn.draw.sprite, tn.draw.text = spr, txt
    if not ok then error(res, 0) end
    return res
  end
end

local function layoutVanillaMenus()
  local c = game.g.controller
  local by = baseMenuY()
  if not c or not by then return end
  for name, w in pairs(VANILLA_PANELS) do
    local m = c.props[name]
    if m and m.relative then
      patchMenuTitle(m, w)
      local rx = centredX(w)
      if m.rel_x ~= rx or m.rel_y ~= by then m:relative(rx, by) end
      local bx = buttonOff(m.rel_x, w)
      if m.back and m.back.reposition and m.back.ox ~= bx then m.back:reposition(bx, m.back.oy) end
    end
  end
end


----------------------------------------------------------------------------
-- Shops: tabs down the left of every vendor, and Craft / Buy / Sell modes.
--
-- Core is the foundation: MudcowCore/shops/<vendor>.json holds every vendor's
-- vanilla stock and prices, sorted into tabs, and each item marked Buy (a single
-- bug or frog, or free) or Craft (materials). A file named
-- mods/data/mudcow_shop_<vendor>.json replaces that starting file.
--
-- Until a mod enables Buy or Sell, everything shows under Craft and there are no
-- mode buttons. Other mods change the shops by registering a function:
--   game.g.mudcow = game.g.mudcow or {}
--   game.g.mudcow.shops = game.g.mudcow.shops or {}
--   game.g.mudcow.shops['MyMod'] = function(shop)
--     shop.add('hopert', 'tool', { item = 'x', craft = { { 'log', 5 } } })
--     shop.set('hopert', 'axe1', { buy = { { 'critter2', 1 } }, sell = { take = 1, give = { 'critter2', 1 } } })
--     shop.remove('hopert', 'mag')
--     shop.enable('buy')            -- every vendor; or shop.enable('sell', 'hopert')
--   end
-- Vendors: hopert, ribbert, kroaka, annura, chauna, dumeril, and bench (the
-- Crafting Bench, empty until a mod adds to it). See README.
----------------------------------------------------------------------------

local SHOP_NPCS = { npc1 = 'hopert', npc2 = 'ribbert', npc3 = 'kroaka', npc4 = 'annura', npc6 = 'chauna', npc7 = 'dumeril' }
local BENCH = 'mudcow_bench'   -- the crafting bench object/item, its shop file is bench.json
-- Hopert makes the bench once a mod has put something on it
local BENCH_ENTRY = { item = BENCH, craft = { { 'log', 10 }, { 'crate1', 1 } } }
local MODE_ICON = { craft = 'sp_mudcow_mode_craft', buy = 'sp_mudcow_mode_buy', sell = 'sp_mudcow_mode_sell' }
local MODE_ORDER = { 'sell', 'buy', 'craft' }   -- bottom of the column upwards (Craft on top)
local MODE_SPRITE_X = { craft = 0, buy = 16, sell = 32 }   -- left to right in mudcow_icons.png, row 5
local MODE_NAME = { buy = 'Buy', craft = 'Craft', sell = 'Sell' }
local MODE_DESC = {
  buy = 'Trade bugs and goods for items.',
  craft = 'Make items from materials.',
  sell = 'Hand items over for resources.',
}
local TAB_NAME = { tool = 'Tools', machine = 'Machines', furniture = 'Furniture' }
local TAB_ICON = { tool = 'hammer1', machine = 'cultivator', furniture = 'crate1' }
local SHOP_SHIFT = 22        -- width added on the left for the tab column
local MAX_TABS, MAX_MODES = 4, 3

local core_id = nil
local shop_data = {}         -- [npc oid] = vendor table, or false for vanilla
local shop_state = {}        -- [npc oid] = { tab = n, mode = 'craft', entry = selected }

local function shopRegistry()
  game.g.mudcow = game.g.mudcow or {}
  game.g.mudcow.shops = game.g.mudcow.shops or {}
  return game.g.mudcow.shops
end

local function decode(raw)
  if type(raw) ~= 'string' then return nil end
  local ok, d = pcall(tn.internals.json.decode, raw)
  if ok and type(d) == 'table' then return d end
  return nil
end

local function copy(v)
  if type(v) ~= 'table' then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

-- the API handed to each mod's shop function
local function shopApi(byname)
  local function vendor(name)
    local d = byname[name]
    if type(d) ~= 'table' then return nil end
    d.tabs = type(d.tabs) == 'table' and d.tabs or {}
    return d
  end
  local function each(d, fn)
    for _, t in ipairs(d.tabs) do
      if type(t.items) == 'table' then
        for i, e in ipairs(t.items) do if type(e) == 'table' and fn(t, i, e) then return true end end
      end
    end
  end
  local api = {}
  function api.add(name, tab, entry, icon)
    local d = vendor(name)
    if not d or type(entry) ~= 'table' then return end
    local t = nil
    for _, x in ipairs(d.tabs) do if x.id == tab then t = x end end
    if not t then
      t = { id = tab, icon = icon or TAB_ICON[tab] or entry.item, items = {} }
      table.insert(d.tabs, t)
    end
    t.items = type(t.items) == 'table' and t.items or {}
    table.insert(t.items, copy(entry))
  end
  function api.set(name, item, fields)
    local d = vendor(name)
    if not d or type(fields) ~= 'table' then return end
    each(d, function(t, i, e)
      if e.item ~= item then return end
      for k, v in pairs(fields) do
        if v == false and k ~= 'unlock' then e[k] = nil else e[k] = copy(v) end
      end
    end)
  end
  function api.remove(name, item)
    local d = vendor(name)
    if not d then return end
    each(d, function(t, i, e)
      if e.item == item then table.remove(t.items, i); return true end
    end)
  end
  function api.enable(mode, name)
    if mode ~= 'buy' and mode ~= 'sell' then return end
    for n, d in pairs(byname) do
      if (name == nil or n == name) and vendor(n) then
        d.enabled = d.enabled or {}
        d.enabled[mode] = true
      end
    end
  end
  return api
end

local shop_reg_count = -1

local function loadShops()
  shop_data = {}
  local files = { [BENCH] = 'bench' }
  for oid, name in pairs(SHOP_NPCS) do files[oid] = name end
  local byname = {}
  for oid, name in pairs(files) do
    local ok, mine = pcall(mod.load, 'mudcow_shop_' .. name .. '.json')
    local data = ok and type(mine) == 'table' and mine or nil
    if not data and core_id then
      data = decode(mod.read(core_id, 'shops/' .. name .. '.json'))
    end
    if data then
      data.enabled = {}
      -- a file can turn modes on itself ("modes": ["buy", "sell"])
      for _, m in ipairs(type(data.modes) == 'table' and data.modes or {}) do
        if m == 'buy' or m == 'sell' then data.enabled[m] = true end
      end
      byname[name] = data
    end
  end
  -- every mod's changes, in a fixed order
  local reg = shopRegistry()
  local ids = {}
  for id, fn in pairs(reg) do if type(fn) == 'function' then table.insert(ids, id) end end
  table.sort(ids)
  local api = shopApi(byname)
  for _, id in ipairs(ids) do pcall(reg[id], api) end
  shop_reg_count = #ids
  -- with the setting on, Hopert sells the bench (even before any mod puts
  -- recipes on it; her call, 2026-12-12)
  if core_cfg.sell_bench and byname.hopert then
    local has = false
    for _, t in ipairs(byname.hopert.tabs or {}) do
      for _, e in ipairs(type(t.items) == 'table' and t.items or {}) do
        if type(e) == 'table' and e.item == BENCH then has = true end
      end
    end
    if not has then api.add('hopert', 'machine', BENCH_ENTRY) end
  end
  for oid, name in pairs(files) do shop_data[oid] = byname[name] or false end
end

local function known(oid)
  return type(oid) == 'string' and oid ~= '' and game.g.dictionary[oid] ~= nil
end

-- which price an entry uses in a mode: with Buy off, Buy items are made under
-- Craft too; Sell only shows once it's on
local function priceOf(data, e, mode)
  local on = data and data.enabled or {}
  if mode == 'craft' then
    if e.craft ~= nil then return e.craft end
    if not on.buy then return e.buy end
    return nil
  end
  if not on[mode] then return nil end
  return e[mode]
end

-- an entry shows if its item and every ingredient exist (so items from mods you
-- don't have are skipped) and it belongs to this world
local function entryShows(data, e, mode)
  if type(e) ~= 'table' or not known(e.item) then return false end
  if e.world and e.world ~= (game.g.world == 'dream' and 'dream' or 'awake') then return false end
  local price = priceOf(data, e, mode)
  if mode == 'sell' then
    return type(price) == 'table' and type(price.give) == 'table' and known(price.give[1])
  end
  if type(price) ~= 'table' then return false end
  for _, ing in ipairs(price) do
    if type(ing) ~= 'table' or not known(ing[1]) then return false end
  end
  return true
end

local function tabItems(data, tab, mode)
  local out = {}
  for _, e in ipairs(type(tab) == 'table' and type(tab.items) == 'table' and tab.items or {}) do
    if entryShows(data, e, mode) then table.insert(out, e) end
  end
  return out
end

-- Craft, plus Buy / Sell when a mod turned them on and something uses them
local function shopModes(data)
  local out = {}
  for _, m in ipairs({ 'craft', 'buy', 'sell' }) do
    if m == 'craft' or (data.enabled and data.enabled[m]) then
      for _, t in ipairs(type(data.tabs) == 'table' and data.tabs or {}) do
        if #tabItems(data, t, m) > 0 then table.insert(out, m); break end
      end
    end
  end
  if #out == 0 then out = { 'craft' } end
  return out
end

local function entryLocked(inst, e)
  local key = e.unlock
  if key == false then return false end
  if not inst.props.unlocks then return false end   -- the bench has no unlocks
  if key == nil then
    local def = game.g.dictionary[e.item]
    key = def and def.progress
  end
  return key ~= nil and not (inst.props.unlocks and inst.props.unlocks[key])
end

local function setRecipe(menu, e, mode)
  local p = menu.props
  local data = shop_data[menu.inst and menu.inst.oid]
  local ings = {}
  if e and mode == 'sell' then
    p.output.props.item = e.sell.give[1]
    p.output.props.count = e.sell.give[2] or 1
    ings = { { e.item, e.sell.take or 1 } }
  elseif e then
    local def = game.g.dictionary[e.item]
    local count = e.count
    if count == nil then
      count = def.recipe and def.recipe[1] or (def.singular and 0 or 1)
    end
    p.output.props.item = e.item
    p.output.props.count = count
    ings = priceOf(data, e, mode) or {}
  else
    p.output.props.item = ''
    p.output.props.count = 0
  end
  for i, r in ipairs(p.recipes) do
    local ing = ings[i]
    r.props.item = ing and ing[1] or ''
    r.props.count = ing and (ing[2] or 1) or 0
  end
end

local function stateOf(inst)
  local st = shop_state[inst.oid]
  if not st then
    st = { tab = 1, mode = 'craft' }
    shop_state[inst.oid] = st
  end
  return st
end

-- fill the 24 slots from the current tab + mode
local function shopStock(inst)
  local data = shop_data[inst.oid] or { tabs = {} }
  local st = stateOf(inst)
  local modes = shopModes(data)
  local okmode = false
  for _, m in ipairs(modes) do if m == st.mode then okmode = true end end
  if not okmode then st.mode = modes[1] end
  local tabs = type(data.tabs) == 'table' and data.tabs or {}
  -- skip to a tab that has something in this mode
  if not tabs[st.tab] or #tabItems(data, tabs[st.tab], st.mode) == 0 then
    st.tab = 1
    for i, t in ipairs(tabs) do
      if #tabItems(data, t, st.mode) > 0 then st.tab = i; break end
    end
  end
  local list = tabs[st.tab] and tabItems(data, tabs[st.tab], st.mode) or {}
  for s, ui in ipairs(inst.props.stock_ui) do
    local e = list[s]
    ui.props.item = e and e.item or ''
    ui.props.mb_entry = e
  end
  -- keep the selection if it's still here, otherwise pick the first
  local keep = nil
  for _, e in ipairs(list) do if e == st.entry then keep = e end end
  st.entry = keep
  if keep and not entryLocked(inst, keep) then
    setRecipe(inst.menu, keep, st.mode)
  else
    st.entry = nil
    setRecipe(inst.menu, nil, st.mode)
    for _, e in ipairs(list) do
      if not entryLocked(inst, e) then
        st.entry = e
        setRecipe(inst.menu, e, st.mode)
        break
      end
    end
  end
  if inst.menu.props.trade then inst:call('change') end
end

-- the game's shop slot, drawn the same way but highlighting by entry
local function shopSlotDraw(ui, x, y)
  ui:drawself()
  local menu = ui:getMenu()
  local inst = menu.inst
  local e = ui.props.mb_entry
  if game.g.gamepad and game.g.highlighted_ui == ui then tn.draw.sprite('sp_shop_slot', 5, x, y) end
  if not e then return end
  inst.props.stock_viewed = inst.props.stock_viewed or {}
  local locked = entryLocked(inst, e)
  if stateOf(inst).entry == e then tn.draw.sprite('sp_shop_slot', 3, x, y) end
  if locked then
    tn.draw.alpha(0.2)
    tn.draw.sprite('sp_' .. e.item .. '_item', 1, x + 1, y + 1)
    tn.draw.alpha(1)
    tn.draw.sprite('sp_shop_slot', 4, x, y)
  else
    tn.draw.sprite('sp_' .. e.item .. '_item', 1, x + 1, y + 1)
    if not inst.props.stock_viewed[e.item] then tn.draw.sprite('sp_book_pingy2', 1, x + 16, y - 2) end
  end
end

local function shopSlotClick(ui)
  local inst = ui:getMenu().inst
  local e = ui.props.mb_entry
  if e and not entryLocked(inst, e) then
    local st = stateOf(inst)
    st.entry = e
    inst.props.stock_viewed = inst.props.stock_viewed or {}
    inst.props.stock_viewed[e.item] = true
    setRecipe(inst.menu, e, st.mode)
  end
  inst:call('change', inst)
end

-- take the ingredients from the open menus, like the game's trade does, but
-- tools (stored with a count of 0) are taken too
local function takeItems(item, needed)
  tn.util.withMenus(function(omenu)
    if not omenu.inst or needed <= 0 then return end
    if game.g.steamdeck and omenu == game.g.player.menu then return end
    for _, slot in ipairs(omenu.slots or {}) do
      local sitem = slot.props.item
      if sitem == 'frog' then sitem = slot.props.stats.species end
      if sitem == item and needed > 0 and slot.props.pet == false then
        local scount = slot.props.count
        if scount == 0 then
          slot:call('clear')
          needed = needed - 1
        elseif scount >= needed then
          slot:call('decr', needed)
          if slot.props.item == 'frog' or slot.props.item == 'net1' then slot:call('clear') end
          needed = 0
        else
          needed = needed - scount
          slot:call('clear')
        end
      end
    end
  end)
end

local function shopTrade(btn)
  local menu = btn:getMenu()
  local inst = menu.inst
  if not btn.props.valid or menu.props.output.props.item == '' then return end
  for _, r in ipairs(menu.props.recipes) do
    if r.props.item ~= '' and r.props.count > 0 then takeItems(r.props.item, r.props.count) end
  end
  local out = menu.props.output.props
  local def = game.g.dictionary[out.item]
  local stats = {}
  if def and def.durability then stats = { hp = def.durability, mhp = def.durability } end
  game.class.item:new(game.g.player.x, game.g.player.y, out.item, out.count, stats)
  if inst.oid ~= BENCH then
    inst.props.croak = true
    inst.props.idle = 3
    inst:alarm(102, 0.2)
  end
  game.g.audio:call('play', 'saw')
  inst:call('change')
end

-- spr is a sprite id; an item id also works (its item icon is used)
local function iconDraw(spr, selected, hovered, x, y)
  tn.draw.sprite('sp_shop_slot', 1, x, y)
  if hovered then tn.draw.sprite('sp_shop_slot', 2, x, y) end
  if selected then tn.draw.sprite('sp_shop_slot', 3, x, y) end
  if spr and not tn.internals.sprites[spr] then spr = 'sp_' .. spr .. '_item' end
  if spr and tn.internals.sprites[spr] then tn.draw.sprite(spr, 1, x + 1, y + 1) end
end

-- show/hide the tab + mode buttons for this vendor's current data
local function layoutShopButtons(inst)
  local data = shop_data[inst.oid]
  local m = inst.menu
  local st = stateOf(inst)
  local tabs = data and type(data.tabs) == 'table' and data.tabs or {}
  local modes = data and shopModes(data) or {}
  for i, ui in ipairs(m.mb_tabs) do
    local t = tabs[i]
    ui.visible = data and t ~= nil and #tabItems(data, t, st.mode) > 0 or false
  end
  -- always Sell, Buy, Craft from the bottom up (whichever this vendor has)
  local ordered = {}
  for _, mode in ipairs(MODE_ORDER) do
    for _, have in ipairs(modes) do if have == mode then table.insert(ordered, mode) end end
  end
  for i, ui in ipairs(m.mb_modes) do
    ui.props.mode = #ordered > 1 and ordered[i] or nil
    ui.visible = ui.props.mode ~= nil
  end
end

local function patchShop(inst)
  local m = inst and inst.menu
  if not m or m.mb_shop or not inst.props.stock_ui or not m.props.trade then return end
  m.mb_shop = true
  -- make room on the left for the tab column
  m:resize(m.w + SHOP_SHIFT, m.h)
  for _, ui in ipairs(m.ui) do
    if ui.ox >= 0 then ui:reposition(ui.ox + SHOP_SHIFT, ui.oy) end
  end
  local mdef = game.g.dictionary[inst.oid] and game.g.dictionary[inst.oid].menu
  if mdef and mdef.help and not mdef.mb_shifted then
    mdef.mb_shifted = true
    for _, h in ipairs(mdef.help) do h[1] = h[1] + SHOP_SHIFT end
  end
  local orig_draw = m.scripts.draw
  m.scripts.draw = function(menu, mx, my, bg)
    if shop_data[inst.oid] and bg == true then
      tn.draw.slice('sp_npc_bg', 1, mx + 6, my + 16, SHOP_SHIFT - 6, 135)
    end
    return orig_draw(menu, mx + SHOP_SHIFT, my, bg)
  end
  -- tabs from the top, modes from the bottom
  m.mb_tabs, m.mb_modes = {}, {}
  for i = 1, MAX_TABS do
    local ui = tn.class.ui:new(7, 18 + (i - 1) * 19, 'sp_shop_slot', m, 'mb_shoptab')
    ui.scripts.draw = function(self, x, y)
      local data = shop_data[inst.oid]
      local t = data and data.tabs[i]
      iconDraw(t and t.icon, stateOf(inst).tab == i, tn.highlighted.ui == self.id, x, y)
    end
    ui.scripts.click = function()
      stateOf(inst).tab = i
      stateOf(inst).entry = nil
      shopStock(inst)
    end
    ui.scripts.tooltip = function()
      local data = shop_data[inst.oid]
      local t = data and data.tabs[i]
      if not t then return nil end
      -- key: the game caches a tooltip by type + desc, so tabs with no desc
      -- would all show the first one hovered
      return { title = t.name or TAB_NAME[t.id] or tostring(t.id or ''), desc = '', key = tostring(i) .. tostring(t.id) }
    end
    m.mb_tabs[i] = ui
  end
  for i = 1, MAX_MODES do
    local ui = tn.class.ui:new(7, 16 + 139 - 2 - i * 19, 'sp_shop_slot', m, 'mb_shopmode')
    ui.scripts.draw = function(self, x, y)
      local data = shop_data[inst.oid]
      local mode = self.props.mode
      local icon = mode and (data and type(data.mode_icons) == 'table' and data.mode_icons[mode] or MODE_ICON[mode])
      iconDraw(icon, stateOf(inst).mode == mode, tn.highlighted.ui == self.id, x, y)
    end
    ui.scripts.click = function(self)
      if not self.props.mode then return end
      local st = stateOf(inst)
      st.mode = self.props.mode
      st.entry = nil
      layoutShopButtons(inst)
      shopStock(inst)
      layoutShopButtons(inst)
    end
    ui.scripts.tooltip = function(self)
      local mode = self.props.mode
      if not mode then return nil end
      return { title = MODE_NAME[mode], desc = MODE_DESC[mode], key = mode }
    end
    m.mb_modes[i] = ui
  end
  -- our stock, slots and trade (each falls back to the game's when vanilla)
  local orig_stock = inst.scripts.stock or function() end
  inst.scripts.stock = function(self, ...)
    if shop_data[self.oid] or self.oid == BENCH then
      shopStock(self)
      layoutShopButtons(self)
    else
      layoutShopButtons(self)
      return orig_stock(self, ...)
    end
  end
  for _, ui in ipairs(inst.props.stock_ui) do
    local od, oc = ui.scripts.draw, ui.scripts.click
    ui.scripts.draw = function(self, x, y)
      if shop_data[inst.oid] or inst.oid == BENCH then return shopSlotDraw(self, x, y) end
      if od then return od(self, x, y) end
      return self:drawself()
    end
    ui.scripts.click = function(self, ...)
      if shop_data[inst.oid] or inst.oid == BENCH then return shopSlotClick(self) end
      if oc then return oc(self, ...) end
    end
  end
  local orig_trade = m.props.trade.scripts.click
  m.props.trade.scripts.click = function(self, ...)
    if shop_data[inst.oid] or inst.oid == BENCH then return shopTrade(self) end
    if orig_trade then return orig_trade(self, ...) end
  end
  inst:call('stock')
end

local function patchShops()
  for oid in pairs(SHOP_NPCS) do patchShop(game.g[oid]) end
end

----------------------------------------------------------------------------
-- crafting bench: a placeable machine whose menu is a shop with no vendor,
-- stocked from bench.json. Placed benches are kept in mods/data (not the game
-- save, which loads before mods and would not know the bench).
----------------------------------------------------------------------------

local benches = {}           -- the bench objects in the world
local fresh_world = false    -- a brand new world in this slot starts with no benches

local function benchDraw(menu, mx, my, bg)
  if bg ~= true then return end
  tn.draw.slice('sp_npc_bg', 1, mx + 6, my + 16, 113, 135)
  -- the bench itself where a vendor would stand
  tn.draw.sprite('sp_' .. BENCH, 1, mx + 38, my + 18, 0, 3, 3)
  tn.draw.sprite('sp_npc_decor', 1, mx + 135, my + 18)
  tn.draw.sprite('sp_npc_decor', 1, mx + 135, my + 84, 0, 1, -1)
  tn.draw.sprite('sp_recipe_plus', 1, mx + 146, my + 65)
  tn.draw.sprite('sp_recipe_plus', 1, mx + 169, my + 65)
  tn.draw.sprite('sp_recipe_arrow2', 1, mx + 133, my + 35)
  tn.draw.sprite('sp_recipe_arrow2', 1, mx + 185, my + 35, 0, -1, 1)
  tn.draw.sprite('sp_recipe_arrow1', 1, mx + 156, my + 47)
  tn.draw.sprite('sp_gui_tank_out', 1, mx + 132, my + 134)
  tn.draw.sprite('sp_gui_tank_out', 1, mx + 155, my + 134)
  tn.draw.sprite('sp_gui_tank_out', 1, mx + 178, my + 134)
end

-- like a vendor's checkCrafting: Trade lights up once every ingredient is there
local function benchChange(self)
  local have = {}
  tn.util.withMenus(function(menu)
    if not menu.inst or not menu.slots then return end
    if game.g.steamdeck and menu == game.g.player.menu then return end
    for _, sl in ipairs(menu.slots) do
      local item = sl.props.item
      if item == 'frog' then item = sl.props.stats.species end
      if item ~= nil and item ~= '' and sl.props.pet == false then
        have[item] = (have[item] or 0) + math.max(sl.props.count, 1)
      end
    end
  end)
  local p = self.menu.props
  local ok = 0
  for _, r in ipairs(p.recipes) do
    r.props.have = math.min(have[r.props.item] or 0, 99)
    r.props.valid = r.props.have >= r.props.count
    if r.props.valid then ok = ok + 1 end
  end
  p.trade.props.valid = ok >= 3 and p.output.props.item ~= ''
  p.trade.visible = not game.g.gamepad
end

local function defineBench(id)
  tn.class.texture:new('mudcow_bench_tex', id .. '/mudcow_bench.png')
  tn.class.sprite:new('sp_' .. BENCH, 'mudcow_bench_tex', 0, 0, 16, 16, 1)
  tn.class.sprite:new('sp_' .. BENCH .. '_item', 'mudcow_bench_tex', 16, 0, 16, 16, 2)
  game.g.dictionary[BENCH] = {
    oid = BENCH, category = 'furniture', tools = { 'mouse', 'hammer' }, hp = { 2, 2 }, depth = -2,
    placeable = BENCH, ground = { 'grass', 'floor', 'inside', 'water', 'mud' },
    menu = { w = 198, h = 161, type = 'sp_menu3', slots = {}, help = {} },
  }
  game.class[BENCH] = {
    new = function(self, x, y, def, layer)
      local obj = game.class.mobj:new(x, y, def or game.g.dictionary[BENCH], layer)
      obj:extend(self)
      local m = obj.menu
      m.label = 'CRAFTING BENCH'
      obj.props.stock_ui = {}
      for s = 1, 24 do
        local ui = game.class.ui_shop:new(8 + ((s - 1) % 6) * 19, 78 + math.floor((s - 1) / 6) * 19, m, '')
        table.insert(obj.props.stock_ui, ui)
      end
      m.props.output = game.class.ui_recipe:new(150, 27, m, 'output')
      m.props.recipe1 = game.class.ui_recipe:new(127, 55, m, 'recipe')
      m.props.recipe2 = game.class.ui_recipe:new(150, 55, m, 'recipe')
      m.props.recipe3 = game.class.ui_recipe:new(173, 55, m, 'recipe')
      m.props.recipes = { m.props.recipe1, m.props.recipe2, m.props.recipe3 }
      m.props.trade = game.class.ui_button:new(126, 138, 'sp_button_trade', m, 'trade', 'ui_npc_trade')
      m.props.trade.props.valid = false
      m.scripts.draw = benchDraw
      table.insert(benches, obj)
      patchShop(obj)
      return obj
    end,
    change = benchChange,
    -- never in the game's own save (see above)
    save = function() return nil end,
  }
  game.g.locale[BENCH .. '_name'] = 'Crafting Bench'
  game.g.locale[BENCH .. '_tooltip'] = 'Place it, then craft things from materials.'
end

local function benchFile()
  return 'mudcow_benches_slot' .. tostring((game.g.settings and game.g.settings.file) or '1') .. '.json'
end

local function saveBenches()
  local list = {}
  for _, b in ipairs(benches) do
    if not b.destroyed then
      table.insert(list, { x = b.x, y = b.y, l = b.layer, a = b.props.awake_only == true, d = b.props.dream_only == true,
        room = b.props.room and b.props.room.props and b.props.room.props.rid or nil })
    end
  end
  mod.save({ benches = list }, benchFile())
end

local function restoreBenches()
  for _, b in ipairs(benches) do
    if not b.destroyed then pcall(function() b:destroy() end) end
  end
  benches = {}
  if fresh_world then
    fresh_world = false
    mod.save({ benches = {} }, benchFile())
    return
  end
  local data = mod.load(benchFile())
  if type(data) ~= 'table' or type(data.benches) ~= 'table' then return end
  for _, p in ipairs(data.benches) do
    local inst = game.class[BENCH]:new(p.x, p.y, game.g.dictionary[BENCH], p.l)
    inst.props.awake_only = p.a
    inst.props.dream_only = p.d
    if p.room and game.g.rooms then inst.props.room = game.g.rooms[p.room] end
    local hidden = (p.a and game.g.world == 'dream') or (p.d and game.g.world == 'awake')
    inst.visible = not hidden
    inst.disabled = hidden
    inst.in_bounds = true
    inst.active = true
  end
end

-- reread the files, rerun every mod's changes and refresh every vendor and bench
local function reloadShops()
  loadShops()
  shop_state = {}
  for oid in pairs(SHOP_NPCS) do
    local inst = game.g[oid]
    if inst and inst.menu and inst.menu.mb_shop then inst:call('stock') end
  end
  for _, b in ipairs(benches) do
    if not b.destroyed then b:call('stock') end
  end
end

-- vanilla bug fix: the game keeps every mod card (and its tick / cross) at its
-- full position, even when scrolled out of the list window, and checks the
-- newest UI first, so hidden cards stole the hover from Back and the links.
-- Trim each card's and button's hover box to the visible window (drawing is
-- unaffected: it uses the sprite, not the bbox).
local MOD_LIST_TOP = 77
local function clipToWindow(ui, top, bottom)
  local t = math.max(ui.bbox.t, top - ui.oy)
  local b = math.min(ui.bbox.b, bottom - ui.oy)
  if t > b then t, b = 1, 0 end   -- fully outside: an empty box never matches
  ui.bbox.t, ui.bbox.b = t, b
  ui.bbox.h = math.max(b - t, 0)
end

local function clipModRows(m)
  local top = MOD_LIST_TOP
  local bottom = MOD_LIST_TOP + tn.util.ternary(game.g.steamdeck, 95, 155) - 1
  for i = 1, #m.mods do
    local row = m.mods[i]
    clipToWindow(row, top, bottom)
    for _, b in ipairs(row.props.buttons) do clipToWindow(b, top, bottom) end
  end
end

local function patchModdingMenu(id)
  tn.class.texture:new('mudcow_ui', id .. '/mudcow_ui.png')
  tn.class.sprite:new('sp_mudcow_gear', 'mudcow_ui', 0, 0, 21, 13, 2)
  -- tab slots, 3 frames each (normal, hovered, selected): Settings tabs at
  -- y 13, Controls subtabs at y 33
  tn.class.sprite:new('sp_mudcow_maintab', 'mudcow_ui', 0, 13, 20, 20, 3)
  tn.class.sprite:new('sp_mudcow_subslot', 'mudcow_ui', 0, 33, 20, 20, 3)
  local menu = game.g.controller and game.g.controller.props.modding
  if not menu or menu.mudcow_patched then return end
  menu.mudcow_patched = true

  local scroll_height = tn.util.ternary(game.g.steamdeck, 95, 155)
  menu.scroller = love.graphics.newCanvas(MOD_CARD_W, scroll_height)

  menu.scripts.draw = function(m, mx, my, bg)
    if bg then
      tn.draw.sprite('sp_book_overlay', tn.util.ternary(game.g.game_state == 'HOME', 2, 1), 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
      local theight = tn.util.ternary(game.g.steamdeck, 110, 155)
      tn.draw.slice('sp_tooltip', 2, mx + 1, my, MOD_PANEL_W, theight + 80)
      tn.draw.slice('sp_menu_bg', 3, mx + 5, my + 75, MOD_CARD_W, theight)
      local tx = mx + bannerOff(m.rel_x, MOD_PANEL_W)
      tn.draw.sprite('sp_button_name', 1, tx, my - 18)
      tn.draw.text(game.g.locale['modding_title'], tx - 5, my - 17, nil, nil, 150, 'center')
      tn.draw.text(game.g.locale['modding_desc'], mx + 9, my + 6, game.g.colors.font_grey, nil, MOD_PANEL_W - 6, 'left')
      if restartNeeded() then drawRestartNote(mx + 9, my + 62) end
    else
      love.graphics.draw(m.scroller, mx + 7, my + 77)
    end
  end

  local orig_refresh = menu.scripts.refresh
  menu.scripts.refresh = function(m, ...)
    local res = orig_refresh(m, ...)
    local reg = registry()
    for i = 1, #m.mods do
      local row = m.mods[i]
      row.bbox.w = MOD_CARD_W
      row.bbox.r = MOD_CARD_W - 1
      row.scripts.draw = drawCard
      for _, b in ipairs(row.props.buttons) do
        b:reposition(b.ox + MOD_EXTRA, b.oy)
      end
      local info = row.props.mod
      local entry = info and reg[info.id]
      if entry and info.active and info.valid and #panelItems(entry) > 0 then
        local gear = game.class.ui_button:new(row.ox + 155, row.oy + 7, 'sp_mudcow_gear', m, 'mudcow_settings')
        gear.dont_draw = true
        gear.voffset_x = row.voffset_x
        gear.voffset_y = row.voffset_y
        gear.scripts.click = function()
          game.g.audio:call('play', 'click')
          m:close()
          M.openModSettings(entry, info.title or entry.title)
        end
        table.insert(row.props.buttons, gear)
      end
    end
    clipModRows(m)
    last_reg_count = regCount()
    return res
  end
end

-- keep the wider menu centred (the game re-centres it for its own width on resize)
local function layoutModdingMenu()
  local menu = game.g.controller and game.g.controller.props.modding
  if not menu or not menu.mudcow_patched then return end
  local rx, ry = modPanelPos()
  local moved = menu.rel_x ~= rx or menu.rel_y ~= ry
  if moved then
    menu:relative(rx, ry)
    if menu.link_workshop then
      menu.link_workshop:reposition(-menu.rel_x + 3, -menu.rel_y + 3)
      menu.link_folder1:reposition(-menu.rel_x + 3, -menu.rel_y + 23)
      menu.link_folder2:reposition(-menu.rel_x + 3, -menu.rel_y + 43)
    end
  end
  local bx = buttonOff(menu.rel_x, MOD_PANEL_W)
  if menu.back and menu.back.ox ~= bx then menu.back:reposition(bx, menu.back.oy) end
  if moved or regCount() ~= last_reg_count then
    menu:call('refresh')
  end
end

----------------------------------------------------------------------------
-- player inventory: slot 1 is the empty hand, 2-10 the hotbar, 11-30 the
-- inventory rows (hidden until opened)
----------------------------------------------------------------------------

local HOTBAR = { 2, 10 }
local INVENTORY = { 11, 30 }

local function playerSlots()
  local p = game.g.player
  return p and p.menu and p.menu.slots
end

-- inventory first: items added to the player (pickups, shift-clicks from other
-- menus) top up a hotbar stack that has room, as before; otherwise they go into
-- the inventory, and only what doesn't fit there goes to the hotbar.
local function stackable(item)
  local def = game.g.dictionary[item]
  return (def and def.singular ~= true) or item:find('hmushroom') ~= nil or item:find('hpowder') ~= nil
end

local function patchAddSlot()
  local orig = game.ui and game.ui.addSlot
  if not orig or game.ui.mudcow_inv_first then return end
  game.ui.mudcow_inv_first = true
  game.ui.addSlot = function(slot, menu, range, fake, use_output)
    local slots = playerSlots()
    local whole = range == nil or (range[1] <= 1 and range[2] >= 30)
    if not core_cfg.inv_first or not slots or menu ~= game.g.player.menu or not whole
      or not slot or not slot.props or (slot.props.item or '') == '' then
      return orig(slot, menu, range, fake, use_output)
    end
    local item, stats = slot.props.item, slot.props.stats
    -- a hotbar stack with room: keep the game's order (top up first)
    if stackable(item) then
      for i = HOTBAR[1], HOTBAR[2] do
        local s = slots[i]
        if s and s.props.item == item and s.props.count < (game.g.slot_max or 999) then
          return orig(slot, menu, range, fake, use_output)
        end
      end
    end
    local count, added = orig(slot, menu, INVENTORY, true, use_output)
    if not added or count > 0 then
      local rest = { props = { item = item, count = count, stats = stats } }
      local c2, a2 = orig(rest, menu, HOTBAR, true, use_output)
      count, added = c2, added or a2
    end
    if fake ~= nil then return count, added end
    -- like the game: clear the source when it all went in, else leave the rest
    if count == 0 then
      if added then slot:call('clear') end
    else
      slot:call('set', item, count)
    end
  end
end

-- auto refill: when a hotbar stack runs out or a tool breaks, the same item
-- (exact id) moves in from the inventory; for tools the most worn one first
local function refillFrom(item)
  local slots = playerSlots()
  local best = nil
  for i = INVENTORY[1], INVENTORY[2] do
    local s = slots[i]
    if s and s.props.item == item then
      local hp = s.props.stats and s.props.stats.hp
      if not best then
        best = s
      elseif hp and ((best.props.stats and best.props.stats.hp) or math.huge) > hp then
        best = s
      end
      if not hp then break end   -- a plain stack: the first one will do
    end
  end
  return best
end

local function refill(slot, item)
  if not core_cfg.auto_refill or item == '' or slot.props.item ~= '' then return end
  local src = refillFrom(item)
  if not src then return end
  slot:call('set', item, src.props.count, copy(src.props.stats or {}))
  src:call('clear')
end

local function patchHotbar()
  local slots = playerSlots()
  if not slots then return end
  for i = HOTBAR[1], HOTBAR[2] do
    local s = slots[i]
    if s and s.scripts and not s.mudcow_refill then
      s.mudcow_refill = true
      for _, name in ipairs({ 'decr', 'use' }) do
        local orig = s.scripts[name]
        if orig then
          s.scripts[name] = function(self, ...)
            local before = self.props.item
            local res = orig(self, ...)
            refill(self, before or '')
            return res
          end
        end
      end
    end
  end
end

----------------------------------------------------------------------------
-- pause menu: Escape in game opens a copy of the title menu (logo, Resume,
-- Settings, Achievements, Modding, Save & Quit) instead of Settings. Settings,
-- Achievements and Modding open as on the title screen, and their Back (or
-- Escape) comes back here.
----------------------------------------------------------------------------

local pause_menu = nil

local function hudOpen()
  local p = game.g.player
  if not p then return end
  p.menu:open()
  if p.props.open then p.utility:open() end
  p.library:open()
  p.gui_tl:open()
  p.gui_tr:open()
end

local function openPause()
  if not pause_menu then return end
  pause_menu:open()
  if game.g.gamepad then
    game.g.highlighted_menu = pause_menu
    game.g.highlighted_ui = pause_menu.resume
  end
end

local function resumeGame()
  if pause_menu then pause_menu:close() end
  game.g.paused = false
  hudOpen()
  game.g.highlighted_menu = nil
  game.g.highlighted_ui = nil
end

-- five buttons 21 apart, each 18 tall (13 slice + 5): 102 px, centred on screen
local PAUSE_H = 4 * 21 + 18
local function pausePos()
  return math.floor((game.g.game_width - 150) / 2), math.floor((game.g.game_height - PAUSE_H) / 2)
end

-- a Back button of a title-screen menu: in game it returns to the pause menu
local function backToPause(menu)
  local b = menu and menu.back
  if not b or b.mudcow_pause_back then return end
  b.mudcow_pause_back = true
  local orig = b.scripts.click
  b.scripts.click = function(self, ...)
    if game.g.game_state ~= 'GAME' then return orig(self, ...) end
    game.g.audio:call('play', 'click')
    menu:close()
    openPause()
  end
end

local function makePauseMenu()
  local c = game.g.controller
  -- createButton lives on the controller class (extend copies it into scripts)
  local cls = game.class.controller
  if pause_menu or not c or not (cls and cls.createButton) or not (tn.class.menu and tn.class.menu.new) then return end
  local m = tn.class.menu:new(0, 0, 0, 0, 'sp_none', false, false, 'mudcow_pause_menu')
  m.is_persistent = true
  m.depth_mod = 10
  m:relative(pausePos())
  m.scripts.draw = function(menu, mx, my, bg)
    if bg ~= true then return end
    -- just the dimming, no logo (she wants the title hidden while paused)
    tn.draw.sprite('sp_book_overlay', 1, 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
  end
  local function button(y, label, fn)
    local b = cls.createButton(cls, 0, y, m, { label = label, type = 'mudcow_pause' })
    b.scripts.click = function()
      game.g.audio:call('play', 'click')
      fn()
    end
    return b
  end
  m.resume = button(0, 'mudcow_menu_resume', resumeGame)
  button(21, 'ui_menu_settings', function()
    m:close()
    c.props.settings.back.props.label = 'ui_menu_back'
    c.props.settings:open()
    if game.g.gamepad then
      game.g.highlighted_menu = c.props.settings
      game.g.highlighted_ui = c.props.settings.back
    end
  end)
  button(42, 'achievements_title', function()
    m:close()
    c.props.achievements:open()
    if game.g.gamepad then
      game.g.highlighted_menu = c.props.achievements
      game.g.highlighted_ui = c.props.achievements.back
    end
  end)
  button(63, 'modding_title', function()
    m:close()
    c.props.modding:open()
    if game.modding and game.modding.getMods then game.modding.getMods() end
    if game.g.gamepad then
      game.g.highlighted_menu = c.props.modding
      game.g.highlighted_ui = c.props.modding.back
    end
  end)
  button(84, 'ui_menu_savequit', function()
    if not game.g.game_saving then
      game.g.game_savequit = true
      game.world.saveGame(game.g.settings.file)
    end
  end)
  pause_menu = m
  for _, name in ipairs({ 'settings', 'achievements', 'modding' }) do backToPause(c.props[name]) end
end

-- Escape while paused: the pause menu resumes; Settings, Achievements and
-- Modding go back to it (Controls and Accessibility still go back to Settings)
pauseEscape = function()
  if not pause_menu or game.g.game_state ~= 'GAME' or not game.g.paused then return false end
  if not (game.g.input and game.g.input:held('ESCAPE')) then return false end
  local c = game.g.controller.props
  if pause_menu.is_open then
    game.g.audio:call('play', 'click')
    resumeGame()
    return true
  end
  if c.controls.is_open or c.a11y.is_open then return false end
  for _, name in ipairs({ 'settings', 'achievements', 'modding' }) do
    if c[name].is_open then
      c[name]:close()
      openPause()
      return true
    end
  end
  return false
end

-- while paused the world under the menus can't be pointed at: no object or
-- floor highlight, no "too far away" or placement hints
worldBlocked = function()
  return game.g.game_state == 'GAME' and game.g.paused == true
end

local function patchTooltip()
  local orig = game.ui and game.ui.getTooltip
  if not orig or game.ui.mudcow_paused_tooltip then return end
  game.ui.mudcow_paused_tooltip = true
  game.ui.getTooltip = function(...)
    if worldBlocked() then
      tn.highlighted.obj = nil
      game.g.highlighted_obj = nil
      game.g.highlighted_floor = nil
      game.g.highlighted_ice = nil
      -- the game's own checks skip the world when a menu is highlighted
      if not game.g.highlighted_menu then game.g.highlighted_menu = pause_menu end
    end
    -- an item with no category (e.g. props Renovation picked up, left in a save
    -- after Renovation was turned off) crashed the game's slot tooltip: such
    -- items show the category "Unknown"
    -- Expand Tooltips on a gamepad: the game expands while LT or RT is pulled;
    -- Core hides the triggers from it and expands while the bound button is held
    local real = game.g.joystick
    local a11y = game.g.settings and game.g.settings.a11y
    local was_expand = a11y and a11y.expand_tooltips
    if game.g.gamepad and real then
      local expand = PAD.isDown(PAD.bindOf('tooltips'))   -- read before the triggers are hidden
      game.g.joystick = PAD.noTriggers(real)
      if a11y and expand then a11y.expand_tooltips = true end
    end
    local ui = game.g.highlighted_ui
    if ui and ui.type == 'slot' and ui.props and ui.props.item and ui.props.item ~= '' then
      local def = game.g.dictionary[ui.props.item]
      if def and def.tooltip_oid then def = game.g.dictionary[def.tooltip_oid] end
      if def and def.category == nil then
        def.category = 'mudcow_unknown'
        if game.g.locale and not game.g.locale.category_mudcow_unknown then
          game.g.locale.category_mudcow_unknown = 'Unknown'
        end
      end
    end
    local ok, res = pcall(orig, ...)
    game.g.joystick = real
    if a11y then a11y.expand_tooltips = was_expand end
    if not ok then error(res, 0) end
    return res
  end
end

local function stepPause()
  -- the game reloads its locale on a language change
  if game.g.locale and not game.g.locale.mudcow_menu_resume then game.g.locale.mudcow_menu_resume = 'Resume' end
  makePauseMenu()
  if not pause_menu then return end
  -- left the game (Save & Quit) or unpaused some other way (gamepad)
  if pause_menu.is_open and (game.g.game_state ~= 'GAME' or not game.g.paused) then pause_menu:close() end
  local rx, ry = pausePos()
  if pause_menu.rel_x ~= rx or pause_menu.rel_y ~= ry then pause_menu:relative(rx, ry) end
end

----------------------------------------------------------------------------
-- tabbed Settings: replaces the game's Settings and Accessibility windows with
-- one window with icon tabs down the left (General, Gameplay, Interface,
-- Controls, Accessibility). Controls is the game's Controls window, which gets
-- the same tab column. Every row has a (?) with a description. Back / Escape
-- leave Settings (title screen or pause menu).
--
-- Other mods add rows to a tab by giving a settings registry item a tab:
--   items = { { key=, label=, type='toggle'|'number'|'key', tab='gameplay', tip='...' } }
-- (those rows show here, not under the wrench), and add whole tabs with:
--   game.g.mudcow.settings_tabs['MyTab'] = { title = 'My Tab', icon = 'sp_x' or item id, order = 1 }
----------------------------------------------------------------------------
-- (its own function: Core's top level is close to Lua's 200-locals limit)
local stepSettings
local function makeSettingsTabs()

  local SET_W = MENU_W         -- the standard panel width (same as Controls)
  local SET_ROW = 21
  local SET_HEAD = 16
  -- the (?) sits at the right edge; each row's control is right-aligned just
  -- left of it, so controls can grow leftward and labels get the rest
  local SET_HELP_X = SET_W - 16
  local CTRL_R = SET_HELP_X - 4          -- right edge of the controls
  local SET_B_X = CTRL_R - 20            -- cross / second scroll button
  local SET_A_X = SET_B_X - 22           -- tick / first scroll button
  local ARROW_W, VALUE_W = 12, 24        -- number rows: < value >
  local KEY_W = 53                       -- sp_button_controls_l
  local TAB_X, TAB_Y, TAB_STEP = 5 - TABW, 4, 22

  local function L(key, fallback)
    return (game.g.locale and game.g.locale[key]) or fallback or key
  end

  local function padOnly() return game.g.gamepad == true or game.g.steamdeck == true end

  -- a11y rows: key -> index of its a11y<N>_name / _tooltip locale strings
  local A11Y_INDEX = { remove_rng = 1, auto_mechanism = 2, expand_tooltips = 3, pool_hints = 4, hc_books = 5,
    hc_tooltips = 6, hc_slots = 7, hc_hints = 8, remove_lighting = 9, focus_mode = 10 }
  local function a11yRow(key, pad_hidden)
    local n = A11Y_INDEX[key]
    return { kind = 'a11y', key = key, label = 'a11y' .. n .. '_name', tip = 'a11y' .. n .. '_tooltip', pad_hidden = pad_hidden }
  end

  local SET_TIPS = {
    mudcow_tip_music = 'Volume of the music.',
    mudcow_tip_sfx = 'Volume of sound effects.',
    mudcow_tip_ambience = 'Volume of the background sounds of the world.',
    mudcow_tip_fullscreen = 'Fill the whole screen with the game.',
    mudcow_tip_borderless = 'Use a borderless window instead of exclusive fullscreen.',
    mudcow_tip_vsync = 'Match the frame rate to your screen to stop tearing.',
    mudcow_tip_hotscroll = 'Which way the mouse wheel moves through the hotbar.',
    mudcow_tip_bookscroll = 'Which way the mouse wheel turns the pages of the books.',
  }
  local SET_TEXT = {
    mudcow_set_general = 'General', mudcow_set_gameplay = 'Gameplay', mudcow_set_interface = 'Interface',
    mudcow_set_controls = 'Keybinds', mudcow_set_gamepad = 'Gamepad', mudcow_set_a11y = 'Accessibility',
    mudcow_pad_reset = 'Reset Mappings',
    mudcow_set_audio = 'Audio', mudcow_set_display = 'Display',
    mudcow_photo_label = 'Photo Mode', mudcow_qstack_label = 'Quickstack',
    mudcow_ctrl_general = 'General', mudcow_ctrl_gameplay = 'Gameplay', mudcow_ctrl_inventory = 'Inventory',
  }

  local SET_TABS = {
    { id = 'general', title = 'mudcow_set_general', icon = 'sp_mudcow_settab_general', rows = {
      { kind = 'header', label = 'mudcow_set_audio' },
      { kind = 'number', key = 'music', label = 'ui_settings_music', tip = 'mudcow_tip_music' },
      { kind = 'number', key = 'sfx', label = 'ui_settings_sfx', tip = 'mudcow_tip_sfx' },
      { kind = 'number', key = 'ambience', label = 'ui_settings_ambience', tip = 'mudcow_tip_ambience' },
      { kind = 'header', label = 'mudcow_set_display' },
      { kind = 'window', key = 'fullscreen', label = 'ui_settings_fullscreen', tip = 'mudcow_tip_fullscreen' },
      { kind = 'window', key = 'borderless', label = 'ui_settings_borderless', tip = 'mudcow_tip_borderless' },
      { kind = 'window', key = 'vsync', label = 'ui_settings_vsync', tip = 'mudcow_tip_vsync' },
      { kind = 'header', label = 'ui_settings_language_title', right = 'ui_settings_language_name' },
      { kind = 'language' },
    } },
    { id = 'gameplay', title = 'mudcow_set_gameplay', icon = 'sp_mudcow_settab_gameplay', rows = {
      { kind = 'pair', key = 'hotscroll', a = 'l', b = 'r', spr_a = 'sp_button_scroll_upleft', spr_b = 'sp_button_scroll_upright',
        label = 'ui_menu_invscroll2', tip = 'mudcow_tip_hotscroll', pad_hidden = true },
      { kind = 'pair', key = 'bookscroll', a = 'u', b = 'd', spr_a = 'sp_button_scroll_upup', spr_b = 'sp_button_scroll_updown',
        label = 'ui_menu_invscroll1', tip = 'mudcow_tip_bookscroll', pad_hidden = true },
      a11yRow('remove_rng'),
      a11yRow('auto_mechanism'),
    } },
    { id = 'interface', title = 'mudcow_set_interface', icon = 'sp_mudcow_settab_interface', rows = {
      a11yRow('pool_hints'),
      a11yRow('expand_tooltips'),
      a11yRow('focus_mode', true),
    } },
    { id = 'controls', title = 'mudcow_set_controls', icon = 'sp_mudcow_settab_controls', controls = true },
    -- every gamepad job, rebindable on its own (PAD.JOBS); subtabs like Keybinds
    { id = 'gamepad', title = 'mudcow_set_gamepad', icon = 'sp_mudcow_settab_gamepad', pad = true },
    { id = 'accessibility', title = 'mudcow_set_a11y', icon = 'sp_mudcow_settab_accessibility', rows = {
      a11yRow('hc_books'),
      a11yRow('hc_tooltips'),
      a11yRow('hc_slots'),
      a11yRow('hc_hints'),
      a11yRow('remove_lighting'),
    } },
  }

  local set_menu = nil         -- our Settings window
  local set_tab = 'general'
  local set_ui = {}            -- rows' and tabs' UI in set_menu (rebuilt per tab)
  local set_rows = {}          -- laid-out rows of the current tab: { row, y }
  local set_h = 0              -- panel height of the current tab
  local set_sig = nil          -- what the current build was made from
  local set_key_wait = nil     -- { entry, item } waiting for a key press
  local controls_tabs = {}     -- tab UI added to the Controls window
  local controls_sig = nil
  local set_mod = nil          -- { entry, title } while showing one mod's settings (its wrench)

  -- a mod's own settings have no tab column
  local function tabw() return set_mod and 0 or TABW end

  local function tabRegistry()
    game.g.mudcow = game.g.mudcow or {}
    game.g.mudcow.settings_tabs = game.g.mudcow.settings_tabs or {}
    return game.g.mudcow.settings_tabs
  end

  -- built-in tabs, then other mods' tabs by order, then id
  local function allTabs()
    local out = {}
    for _, t in ipairs(SET_TABS) do table.insert(out, t) end
    local extra = {}
    for id, t in pairs(tabRegistry()) do
      if type(t) == 'table' then table.insert(extra, { id = id, title = t.title or id, icon = t.icon, order = t.order or 0, custom = true }) end
    end
    table.sort(extra, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.id < b.id end)
    for _, t in ipairs(extra) do table.insert(out, t) end
    return out
  end

  local function tabById(id)
    for _, t in ipairs(allTabs()) do if t.id == id then return t end end
  end
  CTRL.allTabs = allTabs   -- the Keybinds window draws the tab column on a gamepad

  -- other mods' rows for a tab, from the settings registry (items with tab =)
  local function modRows(tab_id)
    local rows, ids = {}, {}
    for id in pairs(registry()) do table.insert(ids, id) end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local entry = registry()[id]
      for _, it in ipairs(entry.items or {}) do
        if it.tab == tab_id then table.insert(rows, { kind = 'mod', entry = entry, item = it, label = it.label, tip = it.tip }) end
      end
    end
    return rows
  end

  -- the Gamepad tab's subtabs (rows of PAD.JOBS ids; books is one row of 4)
  local PAD_SUBTABS = {
    { id = 'general', icon = 'sp_mudcow_ctrltab_general', rows = { { 'pause' }, { 'close' }, { 'book1', 'book2', 'book3', 'book4' },
      { 'claim' }, { 'menuhelp' }, { 'clearpick' }, { 'photo' }, { 'tooltips' } } },
    { id = 'gameplay', icon = 'sp_mudcow_ctrltab_gameplay', rows = { { fixed = 'movement' }, { 'interact' }, { 'eat' }, { 'ribbit' },
      { 'quickstore' }, { 'trade' } } },
    { id = 'inventory', icon = 'sp_mudcow_ctrltab_inventory', rows = { { 'inventory' }, { 'hotbarl' }, { 'hotbarr' }, { 'snap' },
      { 'quickmove' }, { 'dropone' }, { 'sort' }, { 'trash' } } },
  }
  local PAD_FIXED = {
    tooltips = { label = 'Expand Tooltips', icons = { 'lefttrigger', 'righttrigger' }, tip = 'Hold a trigger to see the long tooltips. Always the triggers.' },
    movement = { label = 'Movement', icons = { 'lstick' }, tip = 'Walk with the left stick. In menus the d-pad, A and B move around, select and go back.' },
  }
  local pad_subtab = 'general'
  local function padRows()
    local rows = {}
    for _, t in ipairs(PAD_SUBTABS) do
      if t.id == pad_subtab then
        for _, ids in ipairs(t.rows) do
          if ids.fixed then
            local f = PAD_FIXED[ids.fixed]
            table.insert(rows, { kind = 'padfixed', label = f.label, tip = f.tip, icons = f.icons })
          else
            local j = PAD.JOB[ids[1]]
            table.insert(rows, { kind = 'pad', jobs = ids, label = j.label, tip = j.tip })
          end
        end
      end
    end
    return rows
  end

  local function tabRows(tab)
    if tab.pad then return padRows() end
    local rows = {}
    for _, r in ipairs(tab.rows or {}) do
      if not (r.pad_hidden and padOnly()) then table.insert(rows, r) end
    end
    for _, r in ipairs(modRows(tab.id)) do table.insert(rows, r) end
    return rows
  end

  local function regSignature()
    local parts = {}
    for _, t in ipairs(allTabs()) do table.insert(parts, t.id) end
    for _, t in ipairs(allTabs()) do table.insert(parts, tostring(#modRows(t.id))) end
    table.insert(parts, tostring(padOnly()))
    if set_mod then table.insert(parts, 'mod' .. #panelItems(set_mod.entry)) end
    return table.concat(parts, ',')
  end

  local function saveGameSettings() if game.world.saveSettings then game.world.saveSettings() end end

  -- the value a row shows, and changing it (same effects as the game's buttons)
  local function rowValue(r)
    local s = game.g.settings
    if r.kind == 'number' or r.kind == 'window' or r.kind == 'pair' then return s[r.key] end
    if r.kind == 'a11y' then return s.a11y and s.a11y[r.key] end
    if r.kind == 'mod' then return r.entry.cfg[r.item.key] end
  end

  local function setRow(r, v)
    local s = game.g.settings
    if r.kind == 'number' then
      s[r.key] = math.max(0, math.min(10, v))
      if game.g.audio and game.g.audio.props then game.g.audio.props[r.key .. '_level'] = s[r.key] end
      saveGameSettings()
    elseif r.kind == 'window' then
      s[r.key] = v
      local w, h = love.graphics.getDimensions()
      if r.key == 'fullscreen' and not v then w, h = 1280, 720 end
      if game.ui.queueWindowChange then game.ui.queueWindowChange(w, h) end
      saveGameSettings()
    elseif r.kind == 'pair' then
      s[r.key] = v
      saveGameSettings()
    elseif r.kind == 'a11y' then
      s.a11y[r.key] = v
      saveGameSettings()
    elseif r.kind == 'mod' then
      setValue(r.entry, r.item.key, v)
    end
  end

  local function helpTip(r)
    local title = L(r.label, r.label)
    local desc = r.tip and L(r.tip, r.tip) or ''
    return { title = title, desc = desc, key = r.label }
  end

  -- the hover help button: the game's own (?) with a tooltip
  local function addHelp(menu, list, r, y)
    if not r.tip then return end
    local h = game.class.ui_button:new(SET_HELP_X, y, 'sp_button_helpa11y', menu, 'mudcow_set_help')
    h.scripts.click = function() end
    h.scripts.tooltip = function() return helpTip(r) end
    table.insert(list, h)
  end

  -- the game's key button (sp_button_controls_l) stretched to w: its ends as
  -- drawn, the middle column repeated
  local wide_quads = {}
  local function wideButton(frame, x, y, w)
    local spr = tn.internals.sprites['sp_button_controls_l']
    local q = spr and spr.frames and spr.frames[frame]
    if not q or not q.getViewport or w == KEY_W then
      tn.draw.sprite('sp_button_controls_l', frame, x, y)
      return
    end
    local key = frame
    if not wide_quads[key] then
      local qx, qy, qw, qh = q:getViewport()
      wide_quads[key] = {
        left = love.graphics.newQuad(qx, qy, 4, qh, spr.texture),
        fill = love.graphics.newQuad(qx + 4, qy, 1, qh, spr.texture),
        right = love.graphics.newQuad(qx + qw - 4, qy, 4, qh, spr.texture),
      }
    end
    local wq = wide_quads[key]
    love.graphics.draw(spr.texture, wq.left, x, y)
    love.graphics.draw(spr.texture, wq.fill, x + 4, y, 0, w - 8, 1)
    love.graphics.draw(spr.texture, wq.right, x + w - 4, y)
  end
  -- a stretched button's hover / click box
  local function widen(ui, w)
    if ui.bbox then
      ui.bbox.r = (ui.bbox.l or 0) + w - 1
      ui.bbox.w = w
    end
  end

  local function button(menu, list, x, y, spr, fn)
    local b = game.class.ui_button:new(x, y, spr, menu, 'mudcow_set_btn')
    b.scripts.click = function()
      game.g.audio:call('play', 'click')
      fn()
    end
    table.insert(list, b)
    return b
  end

  -- her glyph for a gamepad button (PAD.glyph), centred; her outline on hover
  local function drawPadIcon(b, x, y, w, h, hover)
    local spr, gw = PAD.glyph(b)
    if not spr or not tn.internals.sprites[spr] then
      if b and b ~= '' then tn.draw.text(b:upper(), x, y + 1, nil, nil, w, 'center') end
      return
    end
    drawGlyph(spr, x + math.floor((w - gw) / 2), y + math.floor((h - 16) / 2), hover)
  end

  local openSettings, leaveSettings   -- below

  -- tab buttons down the left of a window (ours or the Controls window)
  local function addTabs(menu, list)
    for i, t in ipairs(allTabs()) do
      local ui = game.class.ui_button:new(TAB_X, TAB_Y + (i - 1) * TAB_STEP, 'sp_mudcow_maintab', menu, 'mudcow_set_tab')
      ui.scripts.draw = function(self, x, y)
        local cur = (set_menu and set_menu.is_open) and set_tab or 'controls'
        -- her tab slot: normal, hovered or selected
      tn.draw.sprite('sp_mudcow_maintab', (cur == t.id) and 3 or (tn.highlighted.ui == self.id and 2 or 1), x, y)
      local spr = t.icon
      if spr and not tn.internals.sprites[spr] then spr = 'sp_' .. spr .. '_item' end
      if spr and tn.internals.sprites[spr] then tn.draw.sprite(spr, 1, x + 2, y + 2) end
      end
      ui.scripts.click = function()
        game.g.audio:call('play', 'click')
        openSettings(t.id)
      end
      ui.scripts.tooltip = function()
        -- key: the game caches a tooltip by type + desc (all '' here)
        return { title = t.custom and t.title or L(t.title, SET_TEXT[t.title]), desc = '', key = t.id }
      end
      ui.mudcow_tab_id = t.id
      table.insert(list, ui)
    end
  end

  local function destroyAll(list)
    for _, u in ipairs(list) do if u.destroy then u:destroy() end end
    for i = #list, 1, -1 do list[i] = nil end
  end

  -- lay out and make the current tab's rows
  local function buildSettings()
    local m = set_menu
    destroyAll(set_ui)
    set_rows = {}
    local rows
    if set_mod then
      rows = {}
      for _, it in ipairs(panelItems(set_mod.entry)) do
        table.insert(rows, { kind = 'mod', entry = set_mod.entry, item = it, label = it.label, tip = it.tip })
      end
    else
      addTabs(m, set_ui)
      rows = tabRows(tabById(set_tab) or SET_TABS[1])
    end
    local pad_tab = not set_mod and (tabById(set_tab) or {}).pad
    if pad_tab then
      for i, t in ipairs(PAD_SUBTABS) do
        local b = game.class.ui_button:new(8 + (i - 1) * 22, 5, 'sp_mudcow_subslot', m, 'mudcow_set_btn')
        b.scripts.draw = function(self, x, y)
          local frame = (pad_subtab == t.id) and 3 or (tn.highlighted.ui == self.id and 2 or 1)
          tn.draw.sprite('sp_mudcow_subslot', frame, x, y)
          if tn.internals.sprites[t.icon] then tn.draw.sprite(t.icon, 1, x + 2, y + 2) end
        end
        b.mudcow_subtab = true
        b.scripts.click = function()
          game.g.audio:call('play', 'click')
          PAD.wait = nil
          pad_subtab = t.id
          set_sig = nil   -- rebuild
        end
        b.scripts.tooltip = function()
          return { title = L('mudcow_ctrl_' .. t.id, t.id), desc = '', key = 'padtab' .. t.id }
        end
        table.insert(set_ui, b)
      end
    end
    -- a long label wraps (as the game's printf does) before its row's control,
    -- and the row grows
    local font = tn.internals.font_char_active
    local lh = 0
    if font and font.getHeight then lh = font:getHeight() * (font.getLineHeight and font:getLineHeight() or 1) end
    local function textW(t)
      if font and font.getWidth then return font:getWidth(t) end
      return #t * 6
    end
    local y = pad_tab and 30 or 5
    for _, r in ipairs(rows) do
      local mtype = r.kind == 'mod' and r.item.type or nil
      -- the control's width decides where the label has to stop
      local cw = 0
      local opts = (mtype == 'choice') and (r.item.options or {}) or nil
      if r.kind == 'pad' then
        cw = #r.jobs > 1 and (#r.jobs * 24 - 2) or KEY_W
      elseif r.kind == 'padfixed' then
        cw = 0
        for _, ic in ipairs(r.icons) do cw = cw + select(2, PAD.glyph(ic)) + 2 end
        cw = math.max(KEY_W, cw + 4)
      elseif r.kind == 'number' or mtype == 'number' then
        cw = ARROW_W * 2 + VALUE_W
      elseif mtype == 'key' then
        cw = KEY_W
      elseif opts then
        cw = KEY_W
        for _, o in ipairs(opts) do cw = math.max(cw, textW(o.label or '') + 10) end
      elseif r.kind ~= 'header' and r.kind ~= 'language' then
        cw = CTRL_R - SET_A_X
      end
      local lw = CTRL_R - cw - 8 - 6
      local lines = 1
      if r.label and r.kind ~= 'header' and font and font.getWrap and lh > 0 then
        local _, wrapped = font:getWrap(L(r.label, r.label), lw)
        lines = math.max(1, #wrapped)
      end
      local rh = SET_ROW + math.floor((lines - 1) * lh + 0.5)
      table.insert(set_rows, { row = r, y = y, h = rh, lw = lw, cw = cw })
      if r.kind == 'header' then
        y = y + SET_HEAD
      elseif r.kind == 'language' then
        for l, lang in ipairs(game.g.language_list or {}) do
          table.insert(set_ui, game.class.ui_language:new(4 + (l - 1) * 18, y, m, lang))
        end
        y = y + SET_ROW
      else
        local by = y + 2 + math.floor((rh - SET_ROW) / 2)
        addHelp(m, set_ui, r, by)
        if r.kind == 'number' or mtype == 'number' then
          local step = (r.kind == 'mod' and r.item.step) or 1
          local lo = (r.kind == 'mod' and r.item.min) or -math.huge
          local hi = (r.kind == 'mod' and r.item.max) or math.huge
          button(m, set_ui, CTRL_R - cw, by, 'sp_button_left', function() setRow(r, math.max(lo, (rowValue(r) or 0) - step)) end)
          button(m, set_ui, CTRL_R - ARROW_W, by, 'sp_button_right', function() setRow(r, math.min(hi, (rowValue(r) or 0) + step)) end)
        elseif r.kind == 'pair' then
          local a = button(m, set_ui, SET_A_X, by, r.spr_a, function() setRow(r, r.a) end)
          local b = button(m, set_ui, SET_B_X, by, r.spr_b, function() setRow(r, r.b) end)
          a.mudcow_on = function() return rowValue(r) == r.a end
          b.mudcow_on = function() return rowValue(r) == r.b end
        elseif opts then
          -- one button showing the current option; a click moves to the next
          local function cur()
            for i, o in ipairs(opts) do if o.value == rowValue(r) then return i end end
            return 1
          end
          local c = button(m, set_ui, CTRL_R - cw, by, 'sp_button_controls_l', function()
            local o = opts[cur() % #opts + 1]
            if o then setRow(r, o.value) end
          end)
          widen(c, cw)
          c.scripts.draw = function(self, x, yy)
            wideButton(tn.highlighted.ui == self.id and 2 or 1, x, yy, cw)
            local o = opts[cur()]
            tn.draw.text(o and o.label or '', x, yy + 1, nil, nil, cw, 'center')
          end
        elseif mtype == 'key' then
          local k = button(m, set_ui, CTRL_R - cw, by, 'sp_button_controls_l', function() set_key_wait = r end)
          k.scripts.draw = function(self, x, yy)
            local hov = tn.highlighted.ui == self.id
            local frame = (set_key_wait == r) and 3 or (hov and 2 or 1)
            local v = rowValue(r)
            if set_key_wait ~= r and MOUSE_ICON[v or ''] then
              -- left / right / middle / 4 / 5: the glyph replaces the slot (right-aligned)
              drawMouseIcon(v, x + cw - 13, yy, 13, 15, hov)
              return
            end
            if set_key_wait ~= r and (v or ''):match('^mouse%d+$') and drawMouseIcon(v, x, yy, cw, 15, hov) then
              return   -- mouse 6+: glyph + number, no slot
            end
            wideButton(frame, x, yy, cw)
            if set_key_wait ~= r then
              tn.draw.text(keyLabel(rowValue(r)), x, yy + 1, nil, nil, cw, 'center')
            end
          end
        elseif r.kind == 'pad' then
          -- one slot per job; A / click waits for a gamepad button, right click
          -- puts the job back on its default button
          local n = #r.jobs
          local sw = n > 1 and 22 or KEY_W
          for i, id in ipairs(r.jobs) do
            local x = CTRL_R - cw + (i - 1) * 24
            local b = game.class.ui_button:new(x, by, 'sp_button_controls_l', m, 'mudcow_set_btn')
            b.mudcow_pad_job = id
            widen(b, sw)
            b.scripts.click = function(self, mbtn)
              game.g.audio:call('play', 'click')
              if mbtn == 2 or mbtn == 'right' then
                PAD.wait = nil
                PAD.setBind(id, nil)
              else
                PAD.wait = id
              end
            end
            b.scripts.draw = function(self, bx, byy)
              local hov = tn.highlighted.ui == self.id
              local spr = PAD.wait ~= id and PAD.glyph(PAD.bindOf(id))
              if spr and tn.internals.sprites[spr] then
                -- the glyph replaces the slot (her rule)
                drawPadIcon(PAD.bindOf(id), bx, byy, sw, 15, hov)
              else
                wideButton((PAD.wait == id) and 3 or (hov and 2 or 1), bx, byy, sw)
                if PAD.wait ~= id then drawPadIcon(PAD.bindOf(id), bx, byy, sw, 15, hov) end
              end
            end
            table.insert(set_ui, b)
          end
        elseif r.kind == 'padfixed' then
          -- shown, not rebindable: no button, just the slot art and icon(s)
        else   -- toggles: window, a11y, mod toggle
          local on = button(m, set_ui, SET_A_X, by, 'sp_button_check_tick', function() setRow(r, true) end)
          local off = button(m, set_ui, SET_B_X, by, 'sp_button_check_cross', function() setRow(r, false) end)
          on.mudcow_on = function() return rowValue(r) == true end
          off.mudcow_on = function() return rowValue(r) ~= true end
        end
        y = y + rh
      end
    end
    set_h = math.max(STD_H, y + 2)   -- one size for every tab
    -- the Gamepad tab: Reset Mappings above Back (like Keybinds)
    local back_y = set_h + 7
    if pad_tab then
      local reset = game.class.controller.createButton(game.class.controller, buttonOff(m.rel_x, SET_W), set_h + 7, m,
        { label = 'mudcow_pad_reset', type = 'mudcow_set_reset' })
      reset.scripts.click = function()
        game.g.audio:call('play', 'click')
        PAD.wait = nil
        PAD.binds = {}
        mod.save(PAD.binds, PAD.FILE)
      end
      m.pad_reset = reset
      table.insert(set_ui, reset)
      back_y = set_h + 28
    else
      m.pad_reset = nil
    end
    -- Back under the panel, on Settings' own button x
    local back = game.class.controller.createButton(game.class.controller, buttonOff(m.rel_x, SET_W), back_y, m,
      { label = 'ui_menu_back', type = 'mudcow_set_back' })
    back.scripts.click = function()
      game.g.audio:call('play', 'click')
      leaveSettings()
    end
    m.back = back
    table.insert(set_ui, back)
    set_sig = regSignature()
  end

  -- tick / cross and scroll buttons show the current value (frame 3 = chosen)
  local function syncFrames()
    for _, u in ipairs(set_ui) do
      if u.mudcow_on then u.sprite_frame = u.mudcow_on() and 3 or 1 end
    end
  end

  local function drawSettings(menu, mx, my, bg)
    if bg ~= true then return end
    tn.draw.sprite('sp_book_overlay', tn.util.ternary(game.g.game_state == 'HOME', 2, 1), 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
    local tx = mx + bannerOff(menu.rel_x, SET_W)
    tn.draw.sprite('sp_button_name', 1, tx, my - 18)
    local banner
    if set_mod then
      banner = set_mod.title
    else
      local t = tabById(set_tab) or SET_TABS[1]
      banner = (t.custom and t.title or L(t.title, SET_TEXT[t.title])) .. ' ' .. L('ui_menu_settings', 'Settings')
    end
    tn.draw.text(banner, tx - 5, my - 17, nil, nil, 150, 'center')
    tn.draw.slice('sp_tooltip', 2, mx + 1 - tabw(), my, SET_W + tabw(), set_h)
    if not set_mod then tn.draw.sprite('sp_settings_divider', 1, mx + 2, my + 4, 0, 1, set_h - 8) end
    if not set_mod and (tabById(set_tab) or {}).pad then
      tn.draw.sprite('sp_settings_divider', 1, mx + 5, my + 26, 0, SET_W - 10, 1)
    end
    if set_mod and entryNeedsRestart(set_mod.entry) then drawRestartNote(mx + 8, my + set_h - 16) end
    local grey, white = game.g.colors.font_lbgrey, game.g.colors.font_white
    for i, e in ipairs(set_rows) do
      local r, ry = e.row, my + e.y
      if r.kind == 'header' then
        tn.draw.text(L(r.label, SET_TEXT[r.label]), mx + 8, ry, white)
        if r.right then tn.draw.text(L(r.right, ''), mx, ry, grey, nil, SET_W - 6, 'right') end
        tn.draw.sprite('sp_settings_divider', 1, mx + 5, ry + 12, 0, SET_W - 10, 1)
      elseif r.kind ~= 'language' then
        tn.draw.text(L(r.label, r.label), mx + 8, ry + 2, grey, nil, e.lw, 'left')
        if r.kind == 'padfixed' then
          local cx, cy = mx + CTRL_R - e.cw, ry + 2 + math.floor((e.h - SET_ROW) / 2)
          local gx = cx + 2
          for _, ic in ipairs(r.icons) do
            local _, gw = PAD.glyph(ic)
            local slot = math.floor((e.cw - 4) / #r.icons)
            drawPadIcon(ic, gx, cy, slot, 15)
            gx = gx + slot
          end
        end
        if r.kind == 'number' or (r.kind == 'mod' and r.item.type == 'number') then
          local cy = ry + 2 + math.floor((e.h - SET_ROW) / 2)
          tn.draw.text(tostring(rowValue(r)), mx + CTRL_R - ARROW_W - VALUE_W, cy, white, nil, VALUE_W, 'center')
        end
        local nxt = set_rows[i + 1]
        if nxt and nxt.row.kind ~= 'header' then
          tn.draw.sprite('sp_settings_divider', 1, mx + 5, ry + e.h - 2, 0, SET_W - 10, 1)
        end
      end
    end
  end

  local function makeSettingsMenu()
    if set_menu or not game.g.controller or not (game.class.controller and game.class.controller.createButton)
      or not (tn.class.menu and tn.class.menu.new) or not game.class.ui_button then return end
    local m = tn.class.menu:new(0, 0, 0, 0, 'sp_none', false, false, 'mudcow_settings_menu')
    m.is_persistent = true
    m.depth_mod = 10
    m.scripts.draw = drawSettings
    set_menu = m
  end

  local function placeSettings()
    local by = baseMenuY()
    if not set_menu or not by then return end
    local rx = centredX(SET_W + tabw()) + tabw()
    if set_menu.rel_x ~= rx or set_menu.rel_y ~= by then set_menu:relative(rx, by) end
    if set_menu.back then
      local bx = buttonOff(set_menu.rel_x, SET_W)
      if set_menu.back.ox ~= bx then set_menu.back:reposition(bx, set_menu.back.oy) end
    end
  end

  local function cancelRemaps()
    for _, r in ipairs(game.g.remaps or {}) do r.props.remapping = false end
    game.g.remap = nil
    binding = nil
  end

  openSettings = function(tab_id)
    makeSettingsMenu()
    if not set_menu then return end
    local c = game.g.controller.props
    set_key_wait = nil
    set_mod = nil
    if tab_id == 'controls' then
      set_menu:close()
      c.controls:open()
      return
    end
    if c.controls.is_open then
      c.controls:close()
      cancelRemaps()
    end
    set_tab = tab_id or set_tab
    placeSettings()
    buildSettings()
    placeSettings()
    set_menu:open()
  end

  -- one mod's settings (its wrench in the Modding menu), in the same window
  M.openModSettings = function(entry, title)
    makeSettingsMenu()
    if not set_menu then return end
    set_key_wait = nil
    set_mod = { entry = entry, title = title or entry.title }
    placeSettings()
    buildSettings()
    placeSettings()
    set_menu:open()
  end

  leaveSettings = function()
    local c = game.g.controller.props
    set_key_wait = nil
    PAD.wait = nil
    if set_mod then
      -- back to the Modding menu
      set_mod = nil
      if set_menu then set_menu:close() end
      c.modding:open()
      return
    end
    if set_menu then set_menu:close() end
    if c.controls.is_open then
      c.controls:close()
      cancelRemaps()
    end
    if game.g.game_state == 'GAME' then
      openPause()
    else
      c.home:open()
      if game.g.gamepad then
        game.g.highlighted_menu = c.home
        game.g.highlighted_ui = c.home.start
      end
    end
  end

  -- Escape on any tab leaves Settings (not while a key is being bound)
  settingsEscape = function(k)
    if not set_menu then return false end
    local c = game.g.controller.props
    -- Escape cancels waiting for a gamepad button (Gamepad tab)
    if PAD.wait and k == 'escape' then
      PAD.wait = nil
      return true
    end
    if set_key_wait then
      local r = set_key_wait
      set_key_wait = nil
      if k == 'delete' or k == 'backspace' then setValue(r.entry, r.item.key, '')
      elseif k ~= 'escape' then setValue(r.entry, r.item.key, k) end
      return true
    end
    if not (set_menu.is_open or c.controls.is_open) then return false end
    if game.g.remap ~= nil or binding then return false end
    if not (game.g.input and game.g.input:held('ESCAPE')) then return false end
    game.g.audio:call('play', 'click')
    leaveSettings()
    return true
  end

  -- the game draws tooltips on the title screen only while its own
  -- Accessibility or Achievements window is open; draw them for ours
  M.drawSettingsTooltip = function()
    local c = game.g.controller and game.g.controller.props
    if game.g.game_state ~= 'HOME' or not c or not game.g.tooltip or not game.g.tooltip.visible then return end
    if not ((set_menu and set_menu.is_open) or (c.controls and c.controls.is_open)) then return end
    if c.a11y.is_open or c.achievements.is_open then return end
    local tw, th = game.g.tooltip:dimensions()
    local tx = game.g.camera.w - tw - 8
    local ty = game.g.camera.h - th - 8
    tn.draw.slice('sp_tooltip', game.g.settings.a11y.hc_tooltips and 3 or 1, math.floor(tx), math.floor(ty), tw + 2, th + 3)
    love.graphics.draw(game.g.tooltip.text, tx + 5, ty + 3)
    for _, ic in ipairs(game.g.tooltip.icons or {}) do
      if ic[1]:find('sp_key_') == nil and ic[1]:find('sp_gp') == nil then
        tn.draw.sprite('sp_tooltip_icon', 1, math.floor(tx + ic[2]) + 4, math.floor(ty + ic[3]) + 4)
      end
      tn.draw.sprite(ic[1], 1, math.floor(tx + ic[2]) + 4, math.floor(ty + ic[3]) + (ic[1]:find('sp_gp') and 6 or 4))
    end
  end

  -- gamepad: the d-pad / left stick move the highlight between the buttons of
  -- Core's menus (the game's own findUI, as in its menus), B goes back; A is the
  -- game's own (it clicks the highlighted button). Opening one of them on a
  -- gamepad highlights a sensible first button.
  local function ourMenu()
    if set_menu and set_menu.is_open then return set_menu, 'settings' end
    if pause_menu and pause_menu.is_open then return pause_menu, 'pause' end
  end
  -- tabs and subtabs aren't d-pad targets (bumpers / triggers switch them)
  local function isTab(u) return u.mudcow_tab_id ~= nil or u.mudcow_subtab == true end
  local function firstButton(menu, kind)
    if kind == 'pause' then return menu.resume end
    for _, u in ipairs(menu.ui or {}) do
      if u.visible ~= false and not u.destroyed and not isTab(u) and u.type == 'mudcow_set_btn' then return u end
    end
    return menu.back
  end
  -- the game's findUI over the menu's buttons, with the tabs left out
  local function findNoTabs(menu, dir)
    if not game.ui.findUI then return nil end
    local hidden = {}
    for _, u in ipairs(menu.ui or {}) do
      if isTab(u) and u.visible ~= false then u.visible = false; table.insert(hidden, u) end
    end
    local ok, nxt = pcall(game.ui.findUI, menu, dir)
    for _, u in ipairs(hidden) do u.visible = true end
    if not ok then error(nxt, 0) end
    return nxt
  end
  -- LB / RB: previous / next main tab; LT / RT: previous / next subtab
  local function cycleTab(step, from)
    local tabs = allTabs()
    local i = 1
    for n, t in ipairs(tabs) do if t.id == from then i = n end end
    local t = tabs[(i - 1 + step) % #tabs + 1]
    game.g.audio:call('play', 'click')
    PAD.wait = nil
    openSettings(t.id)
  end
  local function cycleSubtab(step)
    if not (tabById(set_tab) or {}).pad then return end
    local i = 1
    for n, t in ipairs(PAD_SUBTABS) do if t.id == pad_subtab then i = n end end
    pad_subtab = PAD_SUBTABS[(i - 1 + step) % #PAD_SUBTABS + 1].id
    game.g.audio:call('play', 'click')
    PAD.wait = nil
    set_sig = nil   -- rebuild
  end
  local TAB_STEP_BTN = { leftshoulder = -1, rightshoulder = 1 }
  local SUB_STEP_BTN = { triggerleft = -1, triggerright = 1 }
  local DIRS = { dpup = 'up', dpdown = 'down', dpleft = 'left', dpright = 'right',
    dpup2 = 'up', dpdown2 = 'down', dpleft2 = 'left', dpright2 = 'right' }
  local pad_held = {}
  PAD.nav = function(gtype, button)
    local menu, kind = ourMenu()
    -- the Controls window opened from Settings: the bumpers move on from it
    local c = game.g.controller and game.g.controller.props
    if not menu and c and c.controls and c.controls.is_open and (TAB_STEP_BTN[button] or SUB_STEP_BTN[button]) then
      if gtype == 'released' then pad_held[button] = nil return true end
      if pad_held[button] then return true end
      pad_held[button] = true
      if TAB_STEP_BTN[button] then
        cycleTab(TAB_STEP_BTN[button], 'controls')
      else
        local i = 1
        for n, t in ipairs(CTRL.TABS) do if t.id == CTRL.tab then i = n end end
        CTRL.tab = CTRL.TABS[(i - 1 + SUB_STEP_BTN[button]) % #CTRL.TABS + 1].id
        CTRL.relayout()
        game.g.audio:call('play', 'click')
      end
      return true
    end
    if not menu then return false end
    local dir = DIRS[button]
    -- no tab switching while a bind waits for its button
    local tabbing = kind == 'settings' and not set_mod and not PAD.wait and (TAB_STEP_BTN[button] or SUB_STEP_BTN[button])
    if gtype == 'released' then
      pad_held[button] = nil
      return dir ~= nil or tabbing ~= nil
    end
    if tabbing then
      -- the triggers repeat 'pressed' every step while held: once per pull
      if pad_held[button] then return true end
      pad_held[button] = true
      if TAB_STEP_BTN[button] then cycleTab(TAB_STEP_BTN[button], set_tab) else cycleSubtab(SUB_STEP_BTN[button]) end
      return true
    end
    if dir then
      -- the stick repeats 'pressed' every step while held: act once per push
      if pad_held[button] then return true end
      pad_held[button] = true
      local cur = game.g.highlighted_ui
      if not cur or not cur.getMenu or cur:getMenu() ~= menu then
        game.g.highlighted_ui = firstButton(menu, kind)
      else
        local nxt = (kind == 'settings') and findNoTabs(menu, dir) or (game.ui.findUI and game.ui.findUI(menu, dir))
        if nxt then game.g.highlighted_ui = nxt end
      end
      game.g.highlighted_menu = menu
      return true
    end
    -- Start / Options on a bind slot unbinds that job
    if button == 'start' and kind == 'settings' and not PAD.wait then
      local u = game.g.highlighted_ui
      if u and u.mudcow_pad_job then
        game.g.audio:call('play', 'click')
        PAD.setBind(u.mudcow_pad_job, '')
        return true
      end
    end
    -- B backs out; the Pause button (wherever it's bound) closes the pause menu
    if button == 'b' or (kind == 'pause' and button == PAD.bindOf('pause')) then
      game.g.audio:call('play', 'click')
      if kind == 'pause' then resumeGame() else leaveSettings() end
      return true
    end
    return false
  end
  -- on a gamepad, keep the highlight inside the open Core menu
  PAD.keepHighlight = function()
    if not game.g.gamepad then return end
    local menu, kind = ourMenu()
    if not menu then return end
    local cur = game.g.highlighted_ui
    if not cur or not cur.getMenu or cur:getMenu() ~= menu or cur.visible == false or cur.destroyed or isTab(cur) then
      game.g.highlighted_ui = firstButton(menu, kind)
      game.g.highlighted_menu = menu
    end
  end

  stepSettings = function()
    for k, v in pairs(SET_TEXT) do if game.g.locale and not game.g.locale[k] then game.g.locale[k] = v end end
    for k, v in pairs(SET_TIPS) do if game.g.locale and not game.g.locale[k] then game.g.locale[k] = v end end
    makeSettingsMenu()
    if not set_menu then return end
    local c = game.g.controller.props
    -- whatever opens the game's Settings or Accessibility opens ours instead
    if c.settings and c.settings.is_open then
      c.settings:close()
      openSettings(set_tab ~= 'controls' and set_tab or 'general')
    end
    if c.a11y and c.a11y.is_open then
      c.a11y:close()
      openSettings('accessibility')
    end
    -- the Controls window: the same tab column, and its Back leaves Settings
    local cm = c.controls
    if cm then
      local sig = regSignature()
      if controls_sig ~= sig then
        destroyAll(controls_tabs)
        addTabs(cm, controls_tabs)
        controls_sig = sig
      end
      -- on a gamepad the bumpers switch tabs; keep the game's d-pad off them
      for _, u in ipairs(controls_tabs) do u.visible = not game.g.gamepad end
      -- the Photo Mode row's (?) (in the empty second-column spot)
    if not cm.mudcow_photo_help and game.class.ui_button then
      local h = game.class.ui_button:new(134 + COL2, 0, 'sp_button_helpa11y', cm, 'mudcow_set_help')
      h.scripts.click = function() end
      h.scripts.tooltip = function()
        local it = nil
        for _, x in ipairs(registry().MudcowCore and registry().MudcowCore.items or {}) do if x.key == 'hud_key' then it = x end end
        return { title = L('mudcow_photo_label', 'Photo Mode'), desc = it and it.tip or '', key = 'photo' }
      end
      cm.mudcow_photo_help = h
    end
    if cm.mudcow_photo_help then
      local h, py = cm.mudcow_photo_help, CTRL.rowY.PHOTO
      h.visible = keyboardMode() and py ~= nil
      if py and h.oy ~= py + 1 and h.reposition then h:reposition(h.ox, py + 1) end
    end
    if cm.back and not cm.back.mudcow_set_back then
        cm.back.mudcow_set_back = true
        cm.back.scripts.click = function()
          game.g.audio:call('play', 'click')
          leaveSettings()
        end
      end
    end
    placeSettings()
    if set_menu.is_open then
      if set_sig ~= regSignature() then buildSettings() end
      syncFrames()
    end
  end
end
makeSettingsTabs()

----------------------------------------------------------------------------
-- mod events
----------------------------------------------------------------------------

M.load = function(id)
  snapshotMods()   -- mod ticks as the game started, for the restart note
  -- only the actions shown in the Controls menu can have a second bind
  local stored = mod.load(DATA_FILE)
  if type(stored) == 'table' then
    for _, slot in ipairs(MENU_SLOTS) do
      local v = stored[slot[1]]
      if type(v) == 'string' and v ~= '' then binds[slot[1]] = v end
    end
  end
  patchInput()
  patchEvents()
  patchControlsMenu()
  patchModdingMenu(id)
  core_id = id
  -- Core's own settings, under its wrench
  local saved = mod.load(CORE_SETTINGS_FILE)
  if type(saved) == 'table' then
    for k, v in pairs(core_cfg) do
      if type(saved[k]) == type(v) then core_cfg[k] = saved[k] end
    end
  end
  registry()[(tostring(id):gsub('^mods/', ''))] = {
    title = 'Mudcow Core', cfg = core_cfg, file = CORE_SETTINGS_FILE,
    items = {
      { key = 'sell_bench', label = 'Hopert Sells Crafting Bench', type = 'toggle',
        tip = 'Hopert sells the Crafting Bench in his Machines tab. Benches you have already placed always work.' },
      { key = 'hide_local_mark', label = 'Hide Non-Workshop Mod Alert', type = 'toggle',
        tip = 'Hides the yellow (!) the Modding menu shows on mods that were not installed from the Steam Workshop.' },
      -- shown as a row in the Controls window (tab = 'controls' keeps it off the wrench)
      { key = 'hud_key', label = 'Photo Mode', type = 'key', tab = 'controls',
        tip = 'Key that hides the HUD, the cursor and your frog for screenshots. Press it again, or <sp_key_escape>, to bring them back.' },
      { key = 'inv_first', label = 'Inventory Fill Priority', type = 'choice', tab = 'gameplay',
        options = { { value = false, label = 'Hotbar' }, { value = true, label = 'Inventory' } },
        tip = 'Where new items go first. Inventory: they fill the inventory and only go to the hotbar once it is full (a hotbar stack with room is still topped up).' },
      { key = 'auto_refill', label = 'Hotbar Auto-Refill', type = 'toggle', tab = 'gameplay',
        tip = 'When a hotbar stack runs out or a tool breaks, the same item moves in from your inventory (the most worn tool first).' },
    },
    changed = function(key)
      if key == 'sell_bench' then reloadShops() end
    end,
  }
  defineBench(id)
  -- all of Core's 16 x 16 icons in one sheet, a row per group (her art):
  -- 1 Settings tabs, 2 Controls subtabs, 3 mouse buttons, 4 mouse buttons
  -- hovered, 5 shop modes
  tn.class.texture:new('mudcow_icons', id .. '/mudcow_icons.png')
  local function icon(name, col, row)
    tn.class.sprite:new(name, 'mudcow_icons', col * 16, row * 16, 16, 16, 1)
  end
  for i, name in ipairs({ 'general', 'gameplay', 'interface', 'controls', 'accessibility', 'gamepad' }) do
    icon('sp_mudcow_settab_' .. name, i - 1, 0)
  end
  for i, name in ipairs({ 'general', 'gameplay', 'inventory' }) do
    icon('sp_mudcow_ctrltab_' .. name, i - 1, 1)
  end
  -- her glyphs (mudcow_glyphs.png, 16 x 16 cells; shoulders 32 wide); each
  -- _hover sprite is her outline, drawn over the glyph
  tn.class.texture:new('mudcow_glyphs', id .. '/mudcow_glyphs.png')
  local function glyph(name, col, row, w)
    tn.class.sprite:new(name, 'mudcow_glyphs', col * 16, row * 16, w or 16, 16, 1)
  end
  for i, name in ipairs({ 'left', 'right', 'middle' }) do
    glyph('sp_mudcow_mouse_' .. name, i - 1, 5)
    glyph('sp_mudcow_mouse_' .. name .. '_hover', 3, 5)
  end
  for i, name in ipairs({ '4', '5', 'any' }) do
    glyph('sp_mudcow_mouse_' .. name, 2 + i * 2, 5)
    glyph('sp_mudcow_mouse_' .. name .. '_hover', 3 + i * 2, 5)
  end
  for t = 1, 4 do   -- face buttons: a column per controller type, rows a / b / x / y
    for r, b in ipairs({ 'a', 'b', 'x', 'y' }) do
      glyph('sp_mudcow_gp_' .. b .. t, 7 + t, r - 1)
      glyph('sp_mudcow_gp_' .. b .. t .. '_hover', 7, 0)
    end
  end
  for row, style in pairs({ [1] = 'xb', [2] = 'ps' }) do
    for col, n in pairs({ [0] = 'rb', [2] = 'rt', [4] = 'lb', [6] = 'lt' }) do
      glyph('sp_mudcow_gp_' .. n .. '_' .. style, col, row, 32)
      glyph('sp_mudcow_gp_' .. n .. '_' .. style .. '_hover', 6, 3, 32)
    end
  end
  for col, n in pairs({ [0] = 'dpad', [1] = 'dpleft', [2] = 'dpdown', [3] = 'dpright', [4] = 'dpup' }) do
    glyph('sp_mudcow_gp_' .. n, col, 3)
    glyph('sp_mudcow_gp_' .. n .. '_hover', 5, 3)
  end
  for col, n in pairs({ [0] = 'plus', [1] = 'minus', [3] = 'menu', [4] = 'view' }) do
    glyph('sp_mudcow_gp_' .. n, col, 4)
    glyph('sp_mudcow_gp_' .. n .. '_hover', 5, 4)
  end
  for col, n in pairs({ [0] = 'lstick', [1] = 'rstick', [2] = 'ltilt', [3] = 'rtilt', [4] = 'lpress', [5] = 'rpress' }) do
    glyph('sp_mudcow_gp_' .. n, col, 0)
    glyph('sp_mudcow_gp_' .. n .. '_hover', 6, 0)
  end
  for mode, x in pairs(MODE_SPRITE_X) do
    icon(MODE_ICON[mode], x / 16, 4)
  end
  -- Escape in game opens the pause menu instead of Settings
  local orig_pause = game.world.pauseGame
  if orig_pause then
    game.world.pauseGame = function(...)
      local res = orig_pause(...)
      makePauseMenu()
      if pause_menu then
        game.g.controller.props.settings:close()
        openPause()
      end
      return res
    end
  end
  local orig_reset = game.world.resetGame
  if orig_reset then
    game.world.resetGame = function(clear, ...)
      if clear == true then fresh_world = true end
      return orig_reset(clear, ...)
    end
  end
  loadShops()
  patchShops()
  patchAddSlot()
  patchTooltip()
  CTRL.patchQuickStore()
  PAD.patch()
  local pb = mod.load(PAD.FILE)
  if type(pb) == 'table' then
    for id, b in pairs(pb) do if PAD.JOB[id] and type(b) == 'string' then PAD.binds[id] = b end end
  end
  PAD.togglePhoto = function() setPhotoMode(not game.g.dev_photo_mode) end
  return true
end

-- start waiting for a gamepad button for a job (used by the tests)
M.padWait = function(id) PAD.wait = id end
M.padBindOf = function(id) return PAD.bindOf(id) end

-- a gamepad button's glyph sprite (used by the tests)
M.padGlyph = function(b) return PAD.glyph(b) end

-- set a gamepad job's button (used by the tests; nil = its default)
M.setPadBind = function(id, button) PAD.setBind(id, button) end

-- pick a Controls subtab (used by the tests)
M.setControlsTab = function(id)
  CTRL.tab = id
  CTRL.relayout()
end

M.start = function()
  game.g.dev_photo_mode = false   -- never carry photo mode into a newly loaded world
  restoreBenches()
end

M.save = function()
  saveBenches()
end

M.step = function(dt)
  wrapEat()
  -- a mod that loaded after Core registers its shop changes late
  local n = 0
  for _, fn in pairs(shopRegistry()) do if type(fn) == 'function' then n = n + 1 end end
  if n ~= shop_reg_count then reloadShops() end
  patchShops()          -- vendors are made again when a save loads
  layoutControlsMenu()
  layoutModdingMenu()
  layoutVanillaMenus()
  stepPause()
  stepSettings()
  if PAD.keepHighlight then PAD.keepHighlight() end
  PAD.stepWait()
  -- Snap/Transfer is the game's SHIFT action (held): its gamepad button
  local cfg = game.g.input and game.g.input.config and game.g.input.config.SHIFT
  if cfg and cfg[2] ~= PAD.bindOf('snap') then cfg[2] = PAD.bindOf('snap') end
  patchHotbar()           -- the player (and its slots) is made again when a save loads
  for k, v in pairs(flash) do
    flash[k] = v - dt
    if flash[k] <= 0 then flash[k] = nil end
  end
end

M.draw = function(kind)
  if kind == 'ui' and M.drawSettingsTooltip then
    love.graphics.push('all')
    love.graphics.setShader()
    M.drawSettingsTooltip()
    love.graphics.pop()
  end
end

return M
