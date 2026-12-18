-- Mudcow Core: the hub of the Mudcow mods. Sections, in file order:
--
--   ACT       every input action: group, defaults, binds (the controls
--             rewrite, step 1: nothing reads it yet)
--   PAD       gamepad: automatic input switching, every gamepad job bindable on
--             its own, lily pad stones on the d-pad, right stick aiming
--   KEYS      second keybinds (keyboard / mouse), Ribbit, Tongue, Quickstack,
--             Photo Mode; the Keybinds window (CTRL) with its subtabs
--   MODMENU   the Modding menu: wider cards, a wrench per mod with settings,
--             the restart note, a vanilla hover fix
--   SHOP      vendor tabs and Craft / Buy / Sell modes from shops/*.json, the
--             shop API for other mods, and the Crafting Bench
--   INV       inventory first, hotbar auto refill
--   PAUSE     the pause menu, the world blocked while paused
--   SET       tabbed Settings (General, Gameplay, Interface, Keybinds,
--             Gamepad, Accessibility), mod settings windows, gamepad menu nav
--
-- Also fixes vanilla bugs: Reset Mappings never saved, mod cards scrolled out
-- of the Modding list stole the hover, items with no category crashed tooltips.
--
-- All mods share one global environment, so everything here is local. Lua
-- allows 200 locals per function and the whole file is one function: keep
-- each section's things in its table, not in new top-level locals.

local M = {}

-- the sections' tables. Each section below is a do ... end block: its locals
-- end with it (so they never count towards the limit of 200), and what other
-- sections use goes in its table
local KEYS, MODMENU, SHOP, INV, PAUSE, SET = {}, {}, {}, {}, {}, {}
local CTRL   -- the Keybinds window (made in KEYS)

----------------------------------------------------------------------------
-- shared helpers
----------------------------------------------------------------------------
local U = {}

-- call fn(...), then always run undo (it puts back whatever was changed for
-- the call); an error in fn is raised again after undo
function U.with(undo, fn, ...)
  local ok, res = pcall(fn, ...)
  undo()
  if not ok then error(res, 0) end
  return res
end

-- the game's mudcow table, shared by the Mudcow mods: game.g.mudcow[name]
-- click a UI the way the engine does (tn_ui :click): with its button and
-- its menu (the game's buttons use the menu, e.g. home_back closes it)
function U.clickUI(u, btn)
  local menu = u.getMenu and u:getMenu() or nil
  return u.scripts.click(u, btn or 1, menu)
end

function U.shared(name)
  game.g.mudcow = game.g.mudcow or {}
  game.g.mudcow[name] = game.g.mudcow[name] or {}
  return game.g.mudcow[name]
end

-- a sprite id, or an item id (its item icon); nil if neither exists
function U.iconSprite(id)
  if not id then return nil end
  if tn.internals.sprites[id] then return id end
  local item = 'sp_' .. id .. '_item'
  if tn.internals.sprites[item] then return item end
  return nil
end

-- her tab slot (mudcow_ui.png) with a 16 x 16 icon: Settings tabs slate,
-- subtabs (slot 'sp_mudcow_subslot') dark green; selected, both light green.
-- frame: 1 normal, 2 hovered (her outline over it), 3 selected
U.HOVER = {}         -- [sprite] = its hover outline (drawn over it for "frame 2")
function U.drawTabSlot(slot, frame, icon, x, y)
  local normal = (slot == 'sp_mudcow_subslot') and 'sp_mudcow_tab_dark' or 'sp_mudcow_tab'
  tn.draw.sprite((frame == 3) and 'sp_mudcow_tab_on' or normal, 1, x - 1, y - 1)
  if frame == 2 then tn.draw.sprite('sp_mudcow_tab_hover', 1, x - 1, y - 1) end
  local spr = U.iconSprite(icon)
  if spr then tn.draw.sprite(spr, 1, x + 2, y + 2) end
end
function U.tabFrame(selected, ui)
  if selected then return 3 end
  return (ui and tn.highlighted.ui == ui.id) and 2 or 1
end

-- a row of subtab buttons along the top of a window (her slot art), added to
-- list: tabs = { { id, icon, title } }, is(id) says which one is selected,
-- pick(id) switches to it
function U.subtabs(menu, tabs, typ, is, pick, list)
  for i, t in ipairs(tabs) do
    local b = game.class.ui_button:new(8 + (i - 1) * 22, 5, 'sp_mudcow_subslot', menu, typ)
    b.mudcow_subtab = true
    b.scripts.draw = function(self, x, y)
      U.drawTabSlot('sp_mudcow_subslot', U.tabFrame(is(t.id), self), t.icon, x, y)
    end
    b.scripts.click = function()
      game.g.audio:call('play', 'click')
      pick(t.id)
    end
    b.scripts.tooltip = function()
      local loc = game.g.locale
      -- key: the game caches a tooltip by type + desc (all '' here)
      return { title = (loc and loc['mudcow_ctrl_' .. t.id]) or t.title or t.id, desc = '', key = typ .. t.id }
    end
    table.insert(list, b)
  end
end

-- the entry step places after the one with id cur, wrapping
function U.cycle(list, cur, step)
  local i = 1
  for n, t in ipairs(list) do if t.id == cur then i = n end end
  return list[(i - 1 + step) % #list + 1]
end

-- on a gamepad, put the highlight on a menu's button
function U.padFocus(menu, ui)
  if game.g.gamepad then
    game.g.highlighted_menu = menu
    game.g.highlighted_ui = ui
  end
end

-- strings Core adds to the game's locale (filled in again whenever the game
-- loads a language)
U.LOCALE = { mudcow_menu_resume = 'Resume', category_mudcow_unknown = 'Unknown' }
function U.fillLocale()
  local loc = game.g.locale
  if not loc or loc == U.locale_done then return end
  for k, v in pairs(U.LOCALE) do if loc[k] == nil then loc[k] = v end end
  U.locale_done = loc
end

----------------------------------------------------------------------------
-- GLYPH: every picture of an input (keyboard key, mouse button, gamepad
-- button) comes from here, from her sheet mudcow_glyphs.png. Keys are her
-- keycaps (small / medium / large) with the key's name in the game's font;
-- mouse and gamepad buttons are her glyphs. Every glyph has a hover outline
-- one pixel bigger all round, drawn over it.
--
-- A glyph's box is its art plus one pixel all round (the hover outline):
-- GLYPH.box() measures it, GLYPH.draw() draws at its top-left, GLYPH.slot()
-- is a bind slot (right-aligned, with the waiting / error look).
----------------------------------------------------------------------------
local GLYPH = {}
do

-- the sheet: { sprite, column, row, cell w, cell h, art box { x, y, w, h } in
-- the cell }; a glyph's _hover sprite is its outline, drawn at the same cell origin
GLYPH.CELLS = {}
GLYPH.ART = {}       -- [sprite] = { ox, oy, w, h }
local function cell(name, col, row, w, art, hover_col, hover_row)
  table.insert(GLYPH.CELLS, { name, col * 16, row * 16, w, 16 })
  if hover_col then table.insert(GLYPH.CELLS, { name .. '_hover', hover_col * 16, (hover_row or row) * 16, w, 16 }) end
  GLYPH.ART[name] = art
end
-- row 1: sticks (plain, tilting, pressed); face buttons per controller type
for i, n in ipairs({ 'lstick', 'rstick', 'ltilt', 'rtilt', 'lpress', 'rpress' }) do cell('sp_mudcow_gp_' .. n, i - 1, 0, 16, { 1, 1, 14, 14 }, 6, 0) end
for t = 1, 4 do   -- columns 9-12: Xbox, Switch, PlayStation, Steam Deck; rows a / b / x / y
  for r, b in ipairs({ 'a', 'b', 'x', 'y' }) do cell('sp_mudcow_gp_' .. b .. t, 7 + t, r - 1, 16, { 2, 1, 13, 13 }, 7, 0) end
end
-- rows 2-3: shoulders and triggers, Xbox style then PlayStation (32 wide)
for row, style in pairs({ [1] = 'xb', [2] = 'ps' }) do
  for col, n in pairs({ [0] = 'rb', [2] = 'rt', [4] = 'lb', [6] = 'lt' }) do
    cell('sp_mudcow_gp_' .. n .. '_' .. style, col, row, 32, { 5, 1, 23, 13 }, 6, 3)
  end
end
-- row 4: the d-pad; row 5: + / - / menu / view, and the mini d-pads (8 x 8)
for col, n in pairs({ [0] = 'dpad', [1] = 'dpleft', [2] = 'dpdown', [3] = 'dpright', [4] = 'dpup' }) do
  cell('sp_mudcow_gp_' .. n, col, 3, 16, { 1, 1, 14, 14 }, 5, 3)
end
for col, n in pairs({ [0] = 'plus', [1] = 'minus', [3] = 'menu', [4] = 'view' }) do
  cell('sp_mudcow_gp_' .. n, col, 4, 16, { 2, 1, 13, 13 }, 5, 4)
end
for n, xy in pairs({ dpleft = { 0, 0 }, dpright = { 8, 0 }, dpdown = { 0, 8 }, dpup = { 8, 8 } }) do
  table.insert(GLYPH.CELLS, { 'sp_mudcow_gp_' .. n .. '_mini', 160 + xy[1], 64 + xy[2], 8, 8 })
  GLYPH.ART['sp_mudcow_gp_' .. n .. '_mini'] = { 0, 0, 8, 8 }
end
-- rows 6-7 (mouse buttons, keycaps): her art sits one pixel lower in the
-- cell than these boxes say (2026-12-13, so keycaps in a paragraph clear the
-- letters that dip below the line); the text on them follows
-- row 6: mouse buttons
for i, n in ipairs({ 'left', 'right', 'middle' }) do cell('sp_mudcow_mouse_' .. n, i - 1, 5, 16, { 3, 1, 11, 13 }, 3) end
for i, n in ipairs({ '4', '5', 'any' }) do cell('sp_mudcow_mouse_' .. n, 2 + i * 2, 5, 16, { 1, 1, 13, 13 }, 3 + i * 2) end
-- col 11: the plain mouse, no button lit (Target Direction; her art 2026-12-15)
cell('sp_mudcow_mouse_plain', 10, 5, 16, { 3, 1, 11, 13 }, 3)
-- row 7: keycaps, small / medium / large
cell('sp_mudcow_key_s', 0, 6, 16, { 3, 1, 11, 13 }, 1)
cell('sp_mudcow_key_m', 2, 6, 32, { 3, 1, 27, 13 }, 4)
cell('sp_mudcow_key_l', 6, 6, 48, { 3, 1, 43, 13 }, 9)

function GLYPH.load(id)
  tn.class.texture:new('mudcow_glyphs', id .. '/mudcow_glyphs.png')
  for _, c in ipairs(GLYPH.CELLS) do tn.class.sprite:new(c[1], 'mudcow_glyphs', c[2], c[3], c[4], c[5], 1) end
end

-- a gamepad button's glyph for the controller type (1 Xbox, 2 Switch,
-- 3 PlayStation, 4 Steam Deck), or nil
local PAD_GLYPH = { dpup = 'dpup', dpdown = 'dpdown', dpleft = 'dpleft', dpright = 'dpright', dpad = 'dpad',
  leftstick = 'lpress', rightstick = 'rpress', lstick = 'ltilt', rstick = 'rtilt' }
local PAD_WIDE = { leftshoulder = 'lb', rightshoulder = 'rb', lefttrigger = 'lt', righttrigger = 'rt',
  triggerleft = 'lt', triggerright = 'rt' }
function GLYPH.padSprite(b)
  local t = game.g.gamepad_type or 1
  if b == 'a' or b == 'b' or b == 'x' or b == 'y' then return 'sp_mudcow_gp_' .. b .. t end
  if PAD_WIDE[b] then return 'sp_mudcow_gp_' .. PAD_WIDE[b] .. '_' .. ((t == 3) and 'ps' or 'xb') end
  if b == 'back' then return (t == 2) and 'sp_mudcow_gp_minus' or 'sp_mudcow_gp_view' end
  if b == 'start' then return (t == 2) and 'sp_mudcow_gp_plus' or 'sp_mudcow_gp_menu' end
  if PAD_GLYPH[b] then return 'sp_mudcow_gp_' .. PAD_GLYPH[b] end
  return nil
end

-- a key's name on its keycap (her abbreviations; left / right Shift, Ctrl
-- and Alt are the same)
local KEY_TEXT = { escape = 'ESC', lshift = 'SHFT', rshift = 'SHFT', lctrl = 'CTRL', rctrl = 'CTRL', lalt = 'ALT', ralt = 'ALT',
  lgui = 'WIN', rgui = 'WIN', ['return'] = 'ENTR', kpenter = 'ENTR', insert = 'INS', delete = 'DEL', backspace = 'BKSP',
  tab = 'TAB', capslock = 'CAPS', numlock = 'NUM', scrolllock = 'SCRL', printscreen = 'PRSC', pause = 'PAUS',
  space = 'SPACE', pageup = 'PGUP', pagedown = 'PGDN', home = 'HOME', ['end'] = 'END', menu = 'MENU',
  up = 'UP', down = 'DOWN', left = 'LEFT', right = 'RIGHT' }
function GLYPH.keyText(k)
  if KEY_TEXT[k] then return KEY_TEXT[k] end
  local kp = k:match('^kp(.+)$')
  if kp then return ('KP' .. kp):upper() end
  return k:upper():sub(1, 5)
end
-- one character: small; up to four: medium; longer: large
function GLYPH.keySize(text)
  if #text <= 1 then return 's' end
  return #text <= 4 and 'm' or 'l'
end
local KEYCAP = { s = 'sp_mudcow_key_s', m = 'sp_mudcow_key_m', l = 'sp_mudcow_key_l' }
local MOUSE = { mouse1 = 'sp_mudcow_mouse_left', mouse2 = 'sp_mudcow_mouse_right', mouse3 = 'sp_mudcow_mouse_middle',
  mouse4 = 'sp_mudcow_mouse_4', mouse5 = 'sp_mudcow_mouse_5' }
local ARROW = { up = true, down = true, left = true, right = true }

-- what to draw for an input: { spr } (a glyph), { key = size, text } (a
-- keycap) or { any = number } (mouse 6 and up: her mouse icon and the number).
-- small: a one-character place (the rows of four): keycaps stay small, with
-- the key's first letter (the arrows keep the game's little arrow)
local function resolve(kind, token, small, state)
  local r
  if token == nil or token == '' then
    r = { key = small and 's' or 'l', text = '' }
  elseif kind == 'pad' then
    local spr = GLYPH.padSprite(token)
    r = spr and { spr = spr } or { key = small and 's' or 'm', text = token:upper():sub(1, small and 1 or 4) }
  elseif MOUSE[token] then
    r = { spr = MOUSE[token] }
  elseif token:match('^mouse%d+$') then
    r = { any = token:match('^mouse(%d+)$') }
  else
    local text = GLYPH.keyText(token)
    r = { key = GLYPH.keySize(text), text = text }
    if small and r.key ~= 's' then r = { key = 's', text = ARROW[token] and '' or text:sub(1, 1), arrow = ARROW[token] and token } end
  end
  -- waiting for a press: the empty keycap; an error: the keycap (or the empty
  -- one for a glyph). Both in the game's slot colours (GLYPH.tint)
  if state == 'wait' or (state == 'error' and not r.key) then r = { key = small and 's' or 'l', text = '' } end
  r.state = state
  return r
end

local function textWidth(t)
  local font = tn.internals.font_char_active
  if font and font.getWidth then return font:getWidth(t) end
  return #t * 6
end

-- the box (art plus the hover outline's pixel all round) an input takes
local function boxOf(r)
  if r.spr then
    local a = GLYPH.ART[r.spr]
    return a[3] + 2, a[4] + 2
  end
  if r.any then return 15 + 1 + textWidth(r.any), 15 end
  return GLYPH.ART[KEYCAP[r.key]][3] + 2, 15
end
function GLYPH.box(kind, token, small, state)
  return boxOf(resolve(kind, token, small, state))
end

-- where an input's art really is in its box: top offset and height. Her
-- 13-tall glyphs (keycaps, mouse, face buttons, shoulders, + / - / menu /
-- view) sit one pixel lower in the sheet than their box says (so they clear
-- the letters below the line in a paragraph); the 14-tall ones (sticks,
-- d-pad) don't. Used to centre an input exactly (buttons).
function GLYPH.artTop(kind, token)
  local r = resolve(kind, token)
  local a = r.spr and GLYPH.ART[r.spr] or GLYPH.ART[KEYCAP[r.key or 's']]
  if r.any then a = GLYPH.ART['sp_mudcow_mouse_any'] end
  return (a[4] == 13) and 2 or 1, a[4]
end

-- the game's slot colours for waiting (awake green, dream purple, as the
-- game's own sheets) and an error (red), swapped onto her keycap's colours
local KEY_BODY, KEY_SHADE = { 0x40 / 255, 0x5B / 255, 0x66 / 255 }, { 0x30 / 255, 0x45 / 255, 0x4D / 255 }
local function rgb(hex) return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 } end
local TINT = {
  wait = { rgb('65A179'), rgb('4F7D69') },
  wait_dream = { rgb('6C4991'), rgb('533B78') },
  error = { rgb('B65A70'), rgb('8C3B52') },
}
-- draw with up to three colours swapped (a palette swap: her keycaps' waiting
-- / error colours, the buttons' styles). from / to: { c1, c2, c3 } (rgb 0-1)
local swap_shader = nil
function GLYPH.recolour(from, to, fn)
  if not love.graphics.newShader then return fn() end
  if swap_shader == nil then
    local ok, sh = pcall(love.graphics.newShader, [[
      extern vec3 from1; extern vec3 from2; extern vec3 from3;
      extern vec3 to1; extern vec3 to2; extern vec3 to3;
      vec4 effect(vec4 colour, Image tex, vec2 tc, vec2 sc) {
        vec4 p = Texel(tex, tc);
        if (distance(p.rgb, from1) < 0.02) p.rgb = to1;
        else if (distance(p.rgb, from2) < 0.02) p.rgb = to2;
        else if (distance(p.rgb, from3) < 0.02) p.rgb = to3;
        return p * colour;
      }]])
    swap_shader = ok and sh or false
  end
  if not swap_shader then return fn() end
  for i = 1, 3 do
    swap_shader:send('from' .. i, from[i] or from[1])
    swap_shader:send('to' .. i, to[i] or to[1])
  end
  local before = love.graphics.getShader and love.graphics.getShader()
  love.graphics.setShader(swap_shader)
  return U.with(function() love.graphics.setShader(before) end, fn)
end
GLYPH.rgb = rgb

local function withTint(state, fn)
  local colours = state and TINT[(state == 'wait' and game.g.world == 'dream') and 'wait_dream' or state]
  if not colours then return fn() end
  return GLYPH.recolour({ KEY_BODY, KEY_SHADE }, { colours[1], colours[2] }, fn)
end

-- a sprite with its art box's top-left at (x, y), and its outline when hovered
function GLYPH.sprite(spr, x, y, hover)
  local a = GLYPH.ART[spr] or { 0, 0 }
  tn.draw.sprite(spr, 1, x - a[1], y - a[2])
  if hover and tn.internals.sprites[spr .. '_hover'] then tn.draw.sprite(spr .. '_hover', 1, x - a[1], y - a[2]) end
end

local function drawResolved(r, x, y, hover)
  if r.spr then return GLYPH.sprite(r.spr, x + 1, y + 1, hover) end
  if r.any then
    GLYPH.sprite('sp_mudcow_mouse_any', x + 1, y + 1, hover)
    tn.draw.text(r.any, x + 16, y + 2)
    return
  end
  local spr = KEYCAP[r.key]
  withTint(r.state, function() GLYPH.sprite(spr, x + 1, y + 1, hover) end)
  if r.arrow then
    tn.draw.sprite('sp_keybind_' .. r.arrow, 1, x + 4, y + 4)
  elseif r.text ~= '' then
    tn.draw.text(r.text, x + 2, y + 2, nil, nil, GLYPH.ART[spr][3], 'center')
  end
end

-- draw an input with its box's top-left at (x, y). kind: 'key' (keyboard /
-- mouse) or 'pad'. state: nil, 'wait' or 'error'
function GLYPH.draw(kind, token, x, y, hover, state, small)
  drawResolved(resolve(kind, token, small, state), x, y, hover)
end

-- a bind slot: the input right-aligned to rx, with the slot's look (empty:
-- the large keycap, or the small one in a one-character place). opts: small,
-- state, hover, or mx / my to work hover out; dry = only measure; w = the
-- slot's width: the input centred in rx - w .. rx (her call, 2026-12-15).
-- Returns the box: x, y, w, h
function GLYPH.slot(kind, token, rx, y, opts)
  opts = opts or {}
  local r = resolve(kind, token, opts.small, opts.state)
  local w, h = boxOf(r)
  local x = rx - w
  if opts.w then x = rx - opts.w + math.floor((opts.w - w) / 2) end
  if not opts.dry then
    local hover = opts.hover
    if hover == nil and opts.mx then hover = opts.mx >= x and opts.mx < x + w and opts.my >= y and opts.my < y + h end
    drawResolved(r, x, y, hover)
  end
  return x, y, w, h
end

end -- GLYPH


----------------------------------------------------------------------------
-- ACT: every input action (her controls plan, docs/IDEAS.md "Controls
-- redesign"): its group, defaults and binds. Step 1 of the rewrite: the
-- table and its binds file only, nothing reads it yet.
--   group: 'menu' | 'gameplay' | 'interface' (priority: menu, then gameplay,
--          except interface first while an interface is hovered / focused;
--          the first action that can act takes the press)
--   sub:   the Keybinds / Gamepad subtab it shows in
--   key:   two keyboard / mouse binds ('' = none); pad: one gamepad button
--   locked: never rebindable; hold: acts while held
-- Tokens: keys by LÖVE name ('e', 'lshift'), mouse buttons 'mouse1'.., the
-- wheel 'wheel' (one token: the game's Hotbar Scroll setting picks which
-- way is left / right), gamepad buttons by LÖVE name ('a',
-- 'leftshoulder', 'triggerleft'), the sticks 'leftstick' / 'rightstick'
----------------------------------------------------------------------------
local ACT = {}
do

ACT.FILE = 'mudcow_binds.json'   -- new file: old dual_binds / gamepad_binds aren't read (her call: reset to the new defaults)
ACT.GROUPS = { 'menu', 'gameplay', 'interface' }

local function a(id, group, sub, label, key1, key2, pad, extra)
  local t = { id = id, group = group, sub = sub, label = label, key = { key1 or '', key2 or '' }, pad = pad or '' }
  for k, v in pairs(extra or {}) do t[k] = v end
  return t
end
local LOCKED, HOLD = { locked = true }, { hold = true }

ACT.LIST = {
  -- locked (shown, never rebound)
  a('pause', 'menu', 'menu', 'Pause / Close Menu', 'escape', '', 'back', LOCKED),
  a('select', 'menu', 'menu', 'Select', 'mouse1', '', 'a', LOCKED),
  a('up', 'gameplay', 'gameplay', 'Move Up', 'w', '', 'leftstick_up', LOCKED),
  a('down', 'gameplay', 'gameplay', 'Move Down', 's', '', 'leftstick_down', LOCKED),
  a('left', 'gameplay', 'gameplay', 'Move Left', 'a', '', 'leftstick_left', LOCKED),
  a('right', 'gameplay', 'gameplay', 'Move Right', 'd', '', 'leftstick_right', LOCKED),
  a('aim', 'gameplay', 'gameplay', 'Target Direction', 'mouse', '', 'rightstick_aim', LOCKED),
  -- menu
  a('back', 'menu', 'menu', 'Menu Back', 'q', '', 'b'),
  a('proceed', 'menu', 'menu', 'Menu Proceed', 'e', '', 'x'),
  a('tabprev', 'menu', 'menu', 'Previous Tab', '', '', 'leftshoulder'),
  a('tabnext', 'menu', 'menu', 'Next Tab', '', '', 'rightshoulder'),
  a('subprev', 'menu', 'menu', 'Previous Subtab', '', '', 'triggerleft'),
  a('subnext', 'menu', 'menu', 'Next Subtab', '', '', 'triggerright'),
  -- gameplay
  a('interact', 'gameplay', 'gameplay', 'Interact / Use', 'e', 'mouse1', 'a'),
  a('snap', 'gameplay', 'gameplay', 'Snap To Grid', 'lshift', '', 'triggerleft', HOLD),
  a('ribbit', 'gameplay', 'gameplay', 'Ribbit', 'r', '', 'rightstick'),
  a('tongue', 'gameplay', 'gameplay', 'Tongue', 'f', 'mouse2', 'x'),
  a('hop', 'gameplay', 'gameplay', 'Hop', 'space', '', 'b'),
  a('quickstack', 'gameplay', 'gameplay', 'Quickstack', 'q', 'mouse3', 'y'),
  a('inventory', 'gameplay', 'gameplay', 'Inventory', 'b', '', 'start'),
  a('respawn', 'gameplay', 'gameplay', 'Respawn', 'z', '', 'leftstick'),
  a('book1', 'gameplay', 'gameplay', 'Book 1', 'g', '', 'dpup'),
  a('book2', 'gameplay', 'gameplay', 'Book 2', 'n', '', 'dpleft'),
  a('book3', 'gameplay', 'gameplay', 'Book 3', 'j', '', 'dpright'),
  a('book4', 'gameplay', 'gameplay', 'Book 4', 'm', '', 'dpdown'),
  a('focusbooks', 'gameplay', 'gameplay', 'Focus Book Bar', '', '', 'triggerright', HOLD),
  a('photo', 'gameplay', 'gameplay', 'Photo Mode', 'f1', '', ''),
  -- interface
  a('target', 'interface', 'interface', 'Set Target Menu', 't', '', ''),
  a('hotbarl', 'interface', 'interface', 'Hotbar Left', 'wheel', '', 'leftshoulder'),
  a('hotbarr', 'interface', 'interface', 'Hotbar Right', 'wheel', '', 'rightshoulder'),
  a('quickmove', 'interface', 'interface', 'Quick Move', 'lshift', '', 'triggerleft', HOLD),
  a('quickmoveall', 'interface', 'interface', 'Quick Move All But One', 'lctrl', '', 'triggerright', HOLD),
  a('pickup', 'interface', 'interface', 'Pick Up Stack', 'mouse1', '', 'a', LOCKED),
  a('pickhalf', 'interface', 'interface', 'Pick Up Half / Place One', 'mouse2', '', 'x'),
  a('sort', 'interface', 'interface', 'Sort', 'mouse3', '', 'y'),
  a('gather', 'interface', 'interface', 'Gather', '', '', ''),
  a('useitem', 'interface', 'interface', 'Use Inventory Item', 'mouse3', '', 'y'),
  a('trash', 'interface', 'interface', 'Trash Item', 'delete', '', 'rightstick'),
  a('clearpick', 'interface', 'interface', 'Clear Choice', '', '', 'x'),
  a('menuhelp', 'interface', 'interface', 'Menu Help', '', '', 'leftstick'),
  a('tooltips', 'interface', 'interface', 'Expand Tooltips', 'lshift', '', 'triggerleft', HOLD),
}
-- hotbar slots 1-10: locked to 1-9, 0
for i = 1, 10 do
  table.insert(ACT.LIST, a('slot' .. i, 'interface', 'interface', 'Hotbar Slot ' .. i, tostring(i % 10), '', '', LOCKED))
end

-- each action's (?) in the Keybinds and Gamepad tabs
local TIPS = {
  pause = 'Opens the pause menu, or closes the open menu. Always Escape, or View / Back on a gamepad.',
  select = 'Presses buttons in menus. Always left click, or A.',
  aim = 'Where your frog aims and targets: the mouse, or the right stick.',
  back = "Presses the open menu's Back button, and closes books, dialogues and windows. Never the pause menu or the inventory.",
  proceed = "Presses the open window's main button: Trade in a shop or on the Crafting Bench, Next / Claim in the quest book.",
  tabprev = 'Moves to the previous tab of the Settings window.',
  tabnext = 'Moves to the next tab of the Settings window.',
  subprev = 'Moves to the previous subtab (Keybinds, Gamepad).',
  subnext = 'Moves to the next subtab (Keybinds, Gamepad).',
  interact = 'Uses what you hold, or interacts with what is targeted.',
  snap = 'Hold while placing to snap to the grid.',
  ribbit = 'Ribbit! Nearby frogs answer. Hold to charge a croak (it costs hunger), then let go.',
  tongue = 'Catches and eats a bug in front of you. Hold to aim it left or right with the mouse or the right stick (it costs hunger), then let go; let go on your frog, or with the stick at rest, to cancel.',
  hop = 'Tap to hop the way you are moving. Hold to crouch and aim, then let go to hop towards the mouse or the right stick (let go on your frog, or with the stick at rest, to cancel). A hop costs hunger; when you are too hungry it is a short one.',
  quickstack = 'With nothing under the cursor: stores your inventory into the crates nearby.',
  inventory = 'Opens and closes your inventory.',
  respawn = 'Hold to respawn.',
  book1 = 'Opens the first book.', book2 = 'Opens the second book.', book3 = 'Opens the third book.', book4 = 'Opens the fourth book.',
  focusbooks = 'Hold to move along the book bar with the d-pad; A opens a book.',
  photo = 'Hides the HUD, the cursor and your frog for screenshots. Press it again to bring them back.',
  target = 'Over a window: makes it the target of your quick moves.',
  hotbarl = 'Selects the hotbar slot to the left. The wheel follows the Hotbar Scroll setting.',
  hotbarr = 'Selects the hotbar slot to the right. The wheel follows the Hotbar Scroll setting.',
  quickmove = 'Hold while clicking a slot to move it to the other window.',
  quickmoveall = 'Hold while clicking a slot to move all of it but one.',
  pickup = 'Picks up or places a whole stack. Always left click, or A.',
  pickhalf = 'On a slot: picks up half of it, or places one of what you hold.',
  sort = 'On an empty slot: sorts the window.',
  gather = 'On an item: gathers all of it from the window into that slot.',
  useitem = 'On a backpack or pouch: opens it.',
  trash = 'On a slot in your inventory: trashes it.',
  clearpick = 'Clears a picked option (Predictor, Projector).',
  menuhelp = 'Shows the help of the window you are in.',
  tooltips = 'Hold to see the long tooltips.',
}
ACT.BY = {}
for i, t in ipairs(ACT.LIST) do t.order = i ACT.BY[t.id] = t t.tip = TIPS[t.id] end

-- the player's changes: [id] = { key1 =, key2 =, pad = }, only what
-- differs from the defaults ('' = unbound on purpose)
ACT.binds = {}

local function stored(id) return ACT.binds[id] end

-- an action's keyboard binds (k1, k2) and its gamepad button
function ACT.keys(id)
  local t = ACT.BY[id]
  if not t then return '', '' end
  local s = stored(id) or {}
  return s.key1 or t.key[1], s.key2 or t.key[2]
end
function ACT.pad(id)
  local t = ACT.BY[id]
  if not t then return '' end
  local s = stored(id)
  return (s and s.pad) or t.pad
end

local function tidy(id)
  local s, t = ACT.binds[id], ACT.BY[id]
  if not s then return end
  if s.key1 == t.key[1] then s.key1 = nil end
  if s.key2 == t.key[2] then s.key2 = nil end
  if s.pad == t.pad then s.pad = nil end
  if next(s) == nil then ACT.binds[id] = nil end
end

function ACT.save() mod.save(ACT.binds, ACT.FILE) end

-- bind keyboard slot n (1 or 2) to token (nil = its default, '' = none);
-- locked actions are never changed. Returns true if it was set
function ACT.setKey(id, n, token)
  local t = ACT.BY[id]
  if not t or t.locked or (n ~= 1 and n ~= 2) then return false end
  ACT.binds[id] = ACT.binds[id] or {}
  ACT.binds[id]['key' .. n] = token == nil and t.key[n] or token
  tidy(id)
  ACT.save()
  return true
end
function ACT.setPad(id, button)
  local t = ACT.BY[id]
  if not t or t.locked then return false end
  ACT.binds[id] = ACT.binds[id] or {}
  ACT.binds[id].pad = button == nil and t.pad or button
  tidy(id)
  ACT.save()
  return true
end
-- back to the defaults: one action, or every one
function ACT.reset(id)
  if id then ACT.binds[id] = nil else ACT.binds = {} end
  ACT.save()
end
-- every action's keyboard binds back to their defaults (gamepad buttons stay)
function ACT.resetKeys()
  for id in pairs(ACT.binds) do
    ACT.binds[id].key1, ACT.binds[id].key2 = nil, nil
    tidy(id)
  end
  ACT.save()
end
-- every action's gamepad button back to its default (keyboard binds stay)
function ACT.resetPads()
  for id in pairs(ACT.binds) do
    ACT.binds[id].pad = nil
    tidy(id)
  end
  ACT.save()
end

-- is token one of the action's keyboard binds
function ACT.isKey(id, token)
  if token == nil or token == '' then return false end
  local k1, k2 = ACT.keys(id)
  return token == k1 or token == k2
end

-- the actions a token is bound to, in priority order: menu first, then
-- gameplay and interface (interface first when hovered = true), then table
-- order. kind 'key' = keyboard / mouse, 'pad' = gamepad
local RANK = { menu = 1, gameplay = 2, interface = 3 }
local RANK_HOVER = { menu = 1, interface = 2, gameplay = 3 }
function ACT.boundTo(kind, token, hovered)
  local out = {}
  if token == nil or token == '' then return out end
  for _, t in ipairs(ACT.LIST) do
    local hit
    if kind == 'pad' then hit = ACT.pad(t.id) == token
    else local k1, k2 = ACT.keys(t.id) hit = k1 == token or k2 == token end
    if hit then table.insert(out, t) end
  end
  local rank = hovered and RANK_HOVER or RANK
  table.sort(out, function(x, y)
    if rank[x.group] ~= rank[y.group] then return rank[x.group] < rank[y.group] end
    return x.order < y.order
  end)
  return out
end

function ACT.load()
  ACT.binds = {}
  local d = mod.load(ACT.FILE)
  if type(d) ~= 'table' then return end
  for id, s in pairs(d) do
    local t = ACT.BY[id]
    if t and not t.locked and type(s) == 'table' then
      local b = {}
      for _, f in ipairs({ 'key1', 'key2', 'pad' }) do
        if type(s[f]) == 'string' then b[f] = s[f] end
      end
      ACT.binds[id] = b
      tidy(id)
    end
  end
end

end -- ACT


----------------------------------------------------------------------------
-- PAD: the gamepad
----------------------------------------------------------------------------
local PAD = { want = 'kb', guid = nil, busy = false }
do

-- Input mode follows the last real press (her rule, 2026-12-12): a gamepad
-- button switches to gamepad mode with that controller; a keyboard key or mouse
-- button switches back. Stick or mouse movement and the wheel never switch.
-- The game turns gamepad mode on while its chosen controller
-- (settings.joystick) is connected, checked every step in
-- game.gamepad.findJoysticks; Core only tells it which mode is wanted.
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
        local res = U.with(function() game.g.stepstone_options = opts end, orig, self, ...)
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
-- her glyph for a gamepad button (GLYPH) and its cell width (shoulders and
-- triggers are 32 wide)
function PAD.glyph(b)
  local spr = GLYPH.padSprite(b)
  if not spr then return nil, 0 end
  return spr, (GLYPH.ART[spr][3] > 16) and 32 or 16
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
  -- (the game opens book 3 on d-pad right and book 4 on down: ev_gamepad, not its input table)
  { id = 'book3', vb = 'dpright', ctx = function() return inGame() and not PAD.menuCtx() end },
  { id = 'book4', vb = 'dpdown', ctx = function() return inGame() and not PAD.menuCtx() end },
  -- Core's own: presses the open window's Proceed button (KEYS.proceed)
  { id = 'proceed', def = 'x', label = 'Proceed', tip = "Presses the open window's main button: Trade in a shop or on the Crafting Bench, Next / Claim in the quest book." },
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
-- (made once per controller: it's used every step)
function PAD.noTriggers(real)
  if PAD.proxy_of == real then return PAD.proxy end
  PAD.proxy_of = real
  PAD.proxy = setmetatable({
    getGamepadAxis = function(_, axis)
      if axis == 'triggerleft' or axis == 'triggerright' then return 0 end
      return real:getGamepadAxis(axis)
    end,
    isGamepadDown = function(_, v) return PAD.heldAs(real, v) end,
  }, { __index = function(self, k)
    local v = real[k]
    if type(v) ~= 'function' then return v end
    local fn = function(_, ...) return v(real, ...) end
    rawset(self, k, fn)
    return fn
  end })
  return PAD.proxy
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
    -- (a removed object stays in the active list until the game rebuilds it)
    if o.destroyed or o.disabled or not o.visible or o == p or o.oid == 'player' or o.oid == 'room' then return end
    if o.layer ~= p.layer and o.oid ~= 'lift' then return end
    if (o.oid:find('decor') == 1 and o.oid ~= 'decor289' and o.oid ~= 'decor299' and o.oid ~= 'decor300'
      and o.oid ~= 'decor301' and o.oid ~= 'decor302' and o.oid ~= 'decor306' and o.oid ~= 'decor313') or o.oid:find('plants') then return end
    if o.oid:find('stepstone') or not o.bbox then return end
    -- inside, only things in the frog's own room (as the game's hover)
    if p.props.is_inside and (o.props.room == nil or o.props.room.props.rid ~= p.props.rid) then return end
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
PAD.aimTarget, PAD.placing = aimTarget, placing   -- Interact's auto target (KEYS) uses them too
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
PAD.sent = {}        -- [pressed button] = the game's buttons it was handed as
-- (step 5a) the gamepad binds live in ACT; the Gamepad tab's old job ids
-- (until step 6 rebuilds it) name these ACT actions
PAD.OLD_ID = { close = 'back', eat = 'tongue', quickstore = 'quickstack', dropone = 'pickhalf' }
function PAD.bindOf(id)
  return ACT.pad(PAD.OLD_ID[id] or id)
end
function PAD.setBind(id, button)
  ACT.setPad(PAD.OLD_ID[id] or id, button)
end
-- the game's own "a menu is open" for the d-pad (navigation instead of books)
function PAD.menuCtx()
  if PAD.ctx_memo ~= nil then return PAD.ctx_memo end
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
local DPAD = { dpup = true, dpdown = true, dpleft = true, dpright = true }
-- (step 5a) a gamepad press runs the actions bound to its button through the
-- same priority as the keyboard (ACT.boundTo, the first that acts takes it).
-- An action either runs Core's handler (KEYS.ACTS) or hands the game one of
-- its own buttons (PAD.VB: the game's A in the world, its Pause, its
-- Inventory), so the game's gamepad code does those jobs as before.
local function playing()
  local g = game.g
  return g.game_state == 'GAME' and not g.paused and g.player ~= nil
end
PAD.VB = {
  interact = function() return playing() and not PAD.menuCtx() and 'a' or nil end,
  pause = function() return inGame() and not game.g.paused and 'back' or nil end,
  inventory = function() return playing() and 'start' or nil end,
}
-- the press's action: a game button to hand on, true (Core acted), or nil
function PAD.act(t, button)
  local vb = PAD.VB[t.id]
  if vb then return vb() end
  local h = KEYS.ACTS and KEYS.ACTS[t.id]
  if h and h(button) then return true end
  return nil
end
-- hand a press / release to the game as the buttons of its jobs
function PAD.translate(orig, gtype, joystick, button, ...)
  -- the stick's d-pad is the game's own (polled every step)
  if button:sub(-1) == '2' or not PAD.BINDABLE[button] then
    return orig(gtype, joystick, button, ...)
  end
  if gtype == 'pressed' and PAD.sent[button] then
    -- the triggers repeat 'pressed' every step while held: hand them on once
    if button == 'triggerleft' or button == 'triggerright' then return nil end
    -- any other button: its release never came (something ate it), so let
    -- go of what it was handed on as, then this press goes on as usual
    for _, v in ipairs(PAD.sent[button]) do orig('released', joystick, v, ...) end
    PAD.sent[button] = nil
  end
  if gtype == 'released' then
    local sent = PAD.sent[button]
    if not sent then return orig(gtype, joystick, button, ...) end
    PAD.sent[button] = nil
    for _, v in ipairs(sent) do orig('released', joystick, v, ...) end
    return nil
  end
  -- the title screen: Proceed's button presses New Game's Wake Up
  if game.g.game_state == 'HOME' and gtype == 'pressed' and button == ACT.pad('proceed') and KEYS.proceed() then
    PAD.sent[button] = {}
    return nil
  end
  -- the title screen and the pause menu's windows: the game's own buttons
  if not playing() then return orig(gtype, joystick, button, ...) end
  -- Focus Book Bar held: the d-pad / A work the book bar
  if button == ACT.pad('focusbooks') and not PAD.menuCtx() and not PAD.focus then
    local books = PAD.libBooks()
    if books[1] then PAD.focusBook(books[1]) end
  end
  if PAD.bookBarPress(button) then
    PAD.sent[button] = {}
    return nil
  end
  -- an open window: the d-pad navigates (fixed)
  local nav = PAD.menuCtx()
  if nav and DPAD[button] then return orig(gtype, joystick, button, ...) end
  local g = game.g
  local hovered = g.highlighted_menu ~= nil or g.highlighted_ui ~= nil
  for _, t in ipairs(ACT.boundTo('pad', button, hovered)) do
    local r = PAD.act(t, button)
    if r then
      PAD.sent[button] = (type(r) == 'string') and { r } or {}
      if type(r) == 'string' then orig('pressed', joystick, r, ...) end
      return nil
    end
  end
  -- nothing acted: in a window A is still the game's (it clicks the
  -- highlighted button / slot); B never closes the inventory (a view toggle)
  if nav and button == 'a' then return orig(gtype, joystick, button, ...) end
  PAD.sent[button] = {}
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
      U.with(function()
        p.props.onpad = onpad
        for _, st in ipairs(off) do st.disabled = false end
      end, vanilla, ...)
      return res
    end
    game.gamepad.setHighlighted = function(...)
      -- the game nudges placement / floor targeting one tile with LT / RT: it
      -- runs with the triggers hidden, and Core sends the trigger presses itself
      -- (the game polls them in this same function) so trigger binds still work
      local real = game.g.joystick
      if real then game.g.joystick = PAD.noTriggers(real) end
      PAD.in_pick = true   -- the game's own trigger events from in here read 0: ignored
      local res = U.with(function() PAD.in_pick = false; game.g.joystick = real end, pick, ...)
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
  -- (step 5a) the game respawns while LT and RT are both pulled (ev_tock):
  -- Respawn is its own action now, so the tock sees no triggers
  if game.event.tock then
    local tock = game.event.tock
    game.event.tock = function(...)
      local real = game.g.joystick
      if not real then return tock(...) end
      game.g.joystick = PAD.noTriggers(real)
      return U.with(function() game.g.joystick = real end, tock, ...)
    end
  end
  -- (Focus Book Bar) the game's own pick each step keeps the focused book
  if game.gamepad.setHighlighted then
    local sh = game.gamepad.setHighlighted
    game.gamepad.setHighlighted = function(...)
      if PAD.focus then PAD.focusBook(PAD.focus) end
      local res = sh(...)
      if PAD.focus then PAD.focusBook(PAD.focus) end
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
    return U.with(function() s.joystick = saved end, find, ...)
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
      return U.with(function() PAD.busy = false end, orig, gtype, joystick, button, ...)
    end
    -- anything the game does for this press (the A button fakes a left click)
    -- is not a keyboard / mouse press; on a pad X / Y / B no longer pick stones
    -- (the game's own hop to the central pad on A stays)
    PAD.busy = true
    local opts = game.g.stepstone_options
    local on_pad = game.g.player and game.g.player.props.onpad ~= nil and opts and next(opts) ~= nil
    local none = {}
    if on_pad then game.g.stepstone_options = none end
    return U.with(function()
      -- put the stones back unless the game set new ones meanwhile
      if on_pad and game.g.stepstone_options == none then game.g.stepstone_options = opts end
      PAD.busy = false
    end, PAD.translate, orig, gtype, joystick, button, ...)
  end
end

-- (step 5b) Swap Gamepad Sticks (setting): the game and Core read the
-- sticks through the joystick's getGamepadAxis, so swapping there swaps
-- them everywhere (movement on the right stick, aiming on the left). The
-- stick presses stay as bound. Patched once on LÖVE's Joystick methods
local SWAP = { leftx = 'rightx', lefty = 'righty', rightx = 'leftx', righty = 'lefty' }
function PAD.swapPatch(j)
  if not j or PAD.swap_done then return end
  local mt = getmetatable(j)
  local idx = mt and mt.__index
  if type(idx) ~= 'table' or type(idx.getGamepadAxis) ~= 'function' then return end
  PAD.swap_done = true
  local get = idx.getGamepadAxis
  idx.getGamepadAxis = function(self, axis, ...)
    if U.core_cfg and U.core_cfg.swap_sticks and SWAP[axis] then axis = SWAP[axis] end
    return get(self, axis, ...)
  end
end

-- (step 5b) the book bar on a gamepad. Holding Focus Book Bar (out in the
-- world) highlights a book on the bar: the d-pad moves along it, A opens it.
-- With the inventory open the d-pad moves down from its bottom row onto the
-- bar, along it, and back up (vanilla never reached the bar)
function PAD.libBooks()
  local p = game.g.player
  local lib = p and p.library
  local out = {}
  if not lib or not lib.is_open then return out end
  for _, u in ipairs(lib.ui or {}) do
    if type(u.type) == 'string' and u.type:find('^book%d') and u.visible ~= false then table.insert(out, u) end
  end
  table.sort(out, function(a, b) return a.x < b.x end)
  return out
end
function PAD.focusBook(u)
  PAD.focus = u
  if u then game.g.highlighted_ui, game.g.highlighted_menu = u, u:getMenu() end
end
function PAD.focusHeld() return PAD.isDown(ACT.pad('focusbooks')) end
-- a press while Focus Book Bar is held: true when used
function PAD.bookBarPress(button)
  if not playing() or PAD.menuCtx() or not PAD.focusHeld() then return false end
  local books = PAD.libBooks()
  if #books == 0 then return false end
  if not PAD.focus then PAD.focusBook(books[1]) end
  local i = 1
  for k, u in ipairs(books) do if u == PAD.focus then i = k end end
  if button == 'a' then
    local u = books[i]
    if u.scripts and u.scripts.click then U.clickUI(u) end
    return true
  end
  if button == 'dpleft' or button == 'dpup' then i = i - 1
  elseif button == 'dpright' or button == 'dpdown' then i = i + 1
  else return false end
  if i < 1 then i = #books elseif i > #books then i = 1 end
  PAD.focusBook(books[i])
  return true
end
-- the d-pad from the open inventory to the book bar and along it
function PAD.patchFindUI()
  if PAD.find_patched or not (game.ui and game.ui.findUI) then return end
  PAD.find_patched = true
  local find = game.ui.findUI
  game.ui.findUI = function(menu, direction, additional)
    local p = game.g.player
    local cur = game.g.highlighted_ui
    if not (game.g.gamepad and p and p.props.open and not game.g.paused and p.library and p.library.is_open and cur) then
      return find(menu, direction, additional)
    end
    local books = PAD.libBooks()
    if cur.getMenu and cur:getMenu() == p.library then
      if direction == 'down' then return nil end
      if direction == 'up' then return find(p.menu, 'up', nil) end
      local i = 0
      for k, u in ipairs(books) do if u == cur then i = k end end
      return books[i + (direction == 'left' and -1 or 1)]
    end
    local res = find(menu, direction, additional)
    if res == nil and direction == 'down' and #books > 0 then
      local cx, best, bd = cur.x, nil, nil
      for _, u in ipairs(books) do
        local d = math.abs(u.x - cx)
        if not bd or d < bd then best, bd = u, d end
      end
      res = best
    end
    return res
  end
end

-- (the old gamepad_binds.json isn't read: binds reset to her new defaults)
function PAD.load()
  PAD.patch()
end

function PAD.step()
  if PAD.keepHighlight then PAD.keepHighlight() end
  PAD.stepWait()
  PAD.patchFindUI()
  PAD.swapPatch(game.g.joystick)
  -- Focus Book Bar let go: the bar loses the highlight
  if PAD.focus and not PAD.focusHeld() then
    if game.g.highlighted_ui == PAD.focus then game.g.highlighted_ui, game.g.highlighted_menu = nil, nil end
    PAD.focus = nil
  end
end

end -- PAD

-- Core's own settings (wrench in the Modding menu)
local CORE_SETTINGS_FILE = 'mudcow_settings_MudcowCore.json'
local core_cfg = {
  sell_craftingbench = false,   -- Hopert sells the Crafting Bench
  hide_local_mark = false,   -- no yellow (!) on mod cards not from the Workshop
  hud_key = 'f1',            -- toggles the game's photo mode ('' = off)
  inv_first = true,          -- new items fill the inventory before the hotbar
  auto_refill = true,        -- a used-up hotbar slot is refilled from the inventory
  auto_target = true,        -- keyboard: Interact acts on the nearest thing towards the mouse
  swap_sticks = false,       -- gamepad: movement on the right stick, aiming on the left
  pad_books = 'shortcut',    -- gamepad: the d-pad opens books ('shortcut') or only the book bar does ('bookbar')
}
U.core_cfg = core_cfg   -- (PAD reads it: PAD comes before this)

-- the game's own photo mode (the /photo dev command): hides the HUD, cursor,
-- notifications, tooltips and the frog
local PHOTO_MENUS = { 'menu', 'utility', 'gui_tl', 'gui_tr', 'library' }
function U.setPhotoMode(on)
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
function PAD.togglePhoto() U.setPhotoMode(not game.g.dev_photo_mode) end

-- every Settings tab and the Keybinds window share one panel size (her rule,
-- 2026-12-12): 250 wide (the key columns end at 247) and 220 tall
local MENU_W = 250           -- vanilla panel is 185 wide
local STD_H = 220             -- (2026-12-14: 218 -> 220, so the Gamepad tab's Menu subtab fits without scrolling)
-- the Settings tab column sits inside the panel, on its left: the panel is
-- drawn TABW wider to the left, the contents stay where they were
local TABW = 26

-- menu centring: the Settings, Controls, Accessibility, Achievements and
-- Modding menus (title screen and pause) all share Settings' top edge and grow
-- downward, each centred on its own panel. A panel is a sp_tooltip slice of
-- width W drawn at mx + 1, so it shows W + 3 wide; Settings places itself with
-- W + 5, the others with W, which left them 2-3 px right of centre.
U.TITLE_W = 140          -- the sp_button_name title banner
function U.baseMenuY()
  local s = game.g.controller and game.g.controller.props.settings
  return s and s.rel_y
end
function U.centredX(w) return math.floor((game.g.game_width - (w + 5)) / 2) end
function U.titleX(w) return math.floor((w + 5 - U.TITLE_W) / 2) end   -- banner left, from mx
-- the banner and the wide buttons land on exactly the same screen x as
-- Settings' own (banner at its mx + 25, buttons at mx + 20), so nothing shifts
-- by a rounding pixel between menus
function U.settingsX()
  local s = game.g.controller and game.g.controller.props.settings
  return s and s.rel_x
end
function U.bannerOff(rel_x, w)
  local sx = U.settingsX()
  if sx then return sx + 25 - rel_x end
  return U.titleX(w)
end
function U.buttonOff(rel_x, w)
  local sx = U.settingsX()
  if sx then return sx + 20 - rel_x end
  return math.floor((w - 145) / 2)
end

-- a menu's background: the dimming, its title banner and a panel w x h (plus
-- a tab column tabw wide on its left, with a divider). The game's Settings
-- draws the banner before the panel, its Modding menu after: banner_last
function U.drawPanel(menu, mx, my, w, h, title, tabw, banner_last)
  tabw = tabw or 0
  tn.draw.sprite('sp_book_overlay', game.g.game_state == 'HOME' and 2 or 1, 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
  local tx = mx + U.bannerOff(menu.rel_x, w)
  local function banner()
    tn.draw.sprite('sp_button_name', 1, tx, my - 18)
    tn.draw.text(title, tx - 5, my - 17, nil, nil, 150, 'center')
  end
  if not banner_last then banner() end
  tn.draw.slice('sp_tooltip', 2, mx + 1 - tabw, my, w + tabw, h)
  if tabw > 0 then tn.draw.sprite('sp_settings_divider', 1, mx + 2, my + 4, 0, 1, h - 8) end
  if banner_last then banner() end
end

----------------------------------------------------------------------------
-- KEYS: second keybinds, Core's own binds (Photo Mode, Quickstack, Tongue)
-- and the Keybinds window (CTRL)
----------------------------------------------------------------------------
do

-- the game's input actions (game.g.input.config)
local ACTIONS = { 'UP', 'DOWN', 'LEFT', 'RIGHT', 'INVENTORY', 'TARGET', 'RESPAWN', 'BOOK1', 'BOOK2', 'BOOK3', 'BOOK4',
  'ESCAPE', 'SHIFT', 'TRASH', 'ARROW_UP', 'ARROW_DOWN', 'ARROW_LEFT', 'ARROW_RIGHT', 'SPACE' }

local DATA_FILE = 'dual_binds.json'
-- Core's own actions are in ACT now (controls rewrite step 2): the Keybinds
-- window's slots for them read and write ACT's binds (1 = main, 2 = second)
local SLOT_ACT = { TONGUE_MAIN = { 'tongue', 1 }, TONGUE = { 'tongue', 2 }, PROCEED_MAIN = { 'proceed', 1 },
  PROCEED = { 'proceed', 2 }, BACK_MAIN = { 'back', 1 }, BACK = { 'back', 2 }, INTERACT_MAIN = { 'interact', 1 },
  INTERACT = { 'interact', 2 }, QSTACK_MAIN = { 'quickstack', 1 }, QSTACK = { 'quickstack', 2 }, PHOTO = { 'photo', 1 },
  -- (step 3) the game's actions Core runs: their second column is ACT's second bind
  INVENTORY = { 'inventory', 2 }, TARGET = { 'target', 2 }, RESPAWN = { 'respawn', 2 }, BOOK1 = { 'book1', 2 },
  BOOK2 = { 'book2', 2 }, BOOK3 = { 'book3', 2 }, BOOK4 = { 'book4', 2 }, SHIFT = { 'snap', 2 },
  TRASH = { 'trash', 2 }, SPACE = { 'ribbit', 2 } }
-- the game's actions Core runs itself (controls rewrite step 3): [game
-- action] = ACT id. Their main key in the game's input table follows ACT's
-- (the game's own Keybinds buttons still edit it, until step 6); the game
-- never acts on them by itself: Core hands it the action (runGame) when the
-- dispatcher picks it. Movement, Escape and the arrows stay the game's.
local GAME_ACT = { INVENTORY = 'inventory', TARGET = 'target', RESPAWN = 'respawn', BOOK1 = 'book1', BOOK2 = 'book2',
  BOOK3 = 'book3', BOOK4 = 'book4', SHIFT = 'snap', TRASH = 'trash', SPACE = 'ribbit' }
-- held between key presses (keyboard): Respawn (held to respawn) and the
-- game's SHIFT, which is three actions (step 4): Expand Tooltips while the
-- game builds a tooltip, Quick Move over a slot, else Snap To Grid
local GAME_HELD = { RESPAWN = { 'respawn' }, SHIFT = { 'snap' } }
local function heldIds(key)
  if key == 'SHIFT' then
    if KEYS.in_tooltip then return { 'tooltips' } end
    local u = game.g.highlighted_ui
    if u and u.type == 'slot' then return { 'quickmove' } end
  end
  return GAME_HELD[key] or {}
end
local RESERVED = { escape = true, ['/'] = true }

local binds = {}          -- [ACTION] = 'key' or 'mouseN'
local binding = nil       -- action currently waiting for a key
local flash = {}          -- [ACTION] = time left showing the error state
local block_rclick_eat = false    -- set while a right click goes through the game
local menuMouse   -- the Keybinds window's clicks (below)

local function save()
  mod.save(binds, DATA_FILE)
end

local function primaryOf(action)
  local cfgv = game.g.input and game.g.input.config[action]
  return cfgv and cfgv[1] or ''
end

local function mainOf(id) return (ACT.keys(id)) end
local function proceedMain() return mainOf('proceed') end
local function backMain() return mainOf('back') end

local function bindOf(act)
  local sa = SLOT_ACT[act]
  if sa then return (select(sa[2], ACT.keys(sa[1]))) end
  return binds[act]
end

-- a press goes through the dispatcher (KEYS.dispatch): the actions on its key
-- in priority order (ACT.boundTo), and the first that can act takes it.
-- Only / (the console) and Escape while binding stay reserved.

-- right click only eats while Tongue is still bound to it
local function wrapEat()
  local p = game.g.player
  local sc = p and p.scripts
  if not sc or not sc.eat or sc.mb_eat_wrapped then return end
  local orig_eat = sc.eat
  sc.eat = function(...)
    if KEYS.real_eat then return orig_eat(...) end
    if block_rclick_eat then return nil end
    -- the game's right click eats on its press: the Tongue's press instead
    -- (a tap eats on release, a hold charges)
    if KEYS.rclick_tongue then KEYS.HOP.press('mouse2', 'tongue') return nil end
    return orig_eat(...)
  end
  sc.mb_eat_wrapped = true
end
KEYS.wrapEat = wrapEat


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
  if type(act) == 'table' then
    ACT.setKey(act.id, act.n, token)   -- nil = its default
    binding = nil
    return
  end
  local sa = SLOT_ACT[act]
  if sa then
    ACT.setKey(sa[1], sa[2], token)   -- nil = its default
    binding = nil
    return
  end
  if token == nil then
    binds[act] = nil
  else
    binds[act] = token
  end
  binding = nil
  save()
end

----------------------------------------------------------------------------
-- input patch: secondary binds count as "held"
----------------------------------------------------------------------------

local orig_held = nil

-- is a key / mouse button down ('' and the wheel never are)
local function tokenDown(t)
  if t == nil or t == '' then return false end
  if t:find('mouse') == 1 then return love.mouse.isDown(tonumber(t:sub(6)) or 0) end
  local ok, down = pcall(love.keyboard.isDown, t)
  return ok and down
end
KEYS.tokenDown = tokenDown

local function patchInput()
  orig_held = tn.class.input.held
  tn.class.input.held = function(self, key)
    -- an action Core hands the game (runGame) counts as held for that call
    if self == game.g.input and KEYS.force and KEYS.force[key] then return true end
    -- while Core passes one key on for some actions only (KEYS.only / except)
    if self == game.g.input and ((KEYS.only and not KEYS.only[key]) or (KEYS.except and KEYS.except[key])) then
      return false
    end
    -- the game's actions Core runs (keyboard): only the held ones, from ACT's
    -- binds; the others never count by themselves
    if self == game.g.input and GAME_ACT[key] then
      for _, id in ipairs(heldIds(key)) do
        if self.mode == 1 then
          local k1, k2 = ACT.keys(id)
          if tokenDown(k1) or tokenDown(k2) then return true end
        elseif PAD.isDown(ACT.pad(id)) then
          return true
        end
      end
      return false
    end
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
  -- any key on several actions (the game refused a key already in use)
  tn.class.input.remap = function(self, key, mode, val)
    self.config[key][mode] = val
    return true
  end
end

-- a game window is open in the world (inventory, a book, a shop, ...): Close
-- Menu/s is a menu action there
local function gameWindowOpen()
  return game.g.game_state == 'GAME' and not game.g.paused and PAD.menuCtx()
end

-- call the game's key handler with only some actions' keys counting as held
local function gameKeyFor(fn, only, except, ...)
  KEYS.only, KEYS.except = only, except
  return U.with(function() KEYS.only, KEYS.except = nil, nil end, CTRL.gameKey, fn, ...)
end

----------------------------------------------------------------------------
-- Interact (her design, 2026-12-13): a key that does what the gamepad's A
-- does, a left click on the target. With Auto Target on (keyboard mode), when
-- the mouse is over nothing, the target is the nearest thing from the frog
-- towards the mouse (the right stick's rules, PAD.aimTarget; not while holding
-- something placed with the mouse). The hovered thing comes first. Only
-- Interact acts on the auto target: every other press sees what's hovered.
----------------------------------------------------------------------------
local IA = { auto = nil, held = nil, aimed = false }
KEYS.ia = IA

-- a left press / release as the engine makes them (main._mousepressed isn't
-- in the mods' sandbox): the game's mouse event, then the hovered object's click
function IA.mouse(mtype)
  local rx, ry = tn.mouse.rx, tn.mouse.ry
  tn.mouse.down[1] = (mtype == 'pressed')
  game.event.mouse(mtype, rx, ry, 1)
  if mtype == 'pressed' and tn.highlighted.obj ~= nil then
    local inst = tn.internals.objs[tn.highlighted.obj]
    if inst and inst.scripts.click then inst:click(rx, ry, 1) end
  end
end

-- out in the world with nothing open
function IA.inWorld()
  local g = game.g
  return g.game_state == 'GAME' and g.player ~= nil and not g.paused and not g.cutscene and g.book == nil
    and not g.dev_photo_mode and g.highlighted_menu == nil and g.highlighted_ui == nil and not PAD.menuCtx()
end

-- each step: let go of a held Interact (the pick is IA.pick, run from the
-- tooltip hook)
function IA.step()
  local g = game.g
  if IA.held and not tokenDown(IA.held) then
    IA.held, IA.aimed = nil, false
    if not love.mouse.isDown(1) then IA.mouse('released') end
  end
  if g.highlighted_obj and g.highlighted_obj.destroyed then g.highlighted_obj = nil end
end

-- the game's "can't be reached" for what's under the mouse (cl_mouse error):
-- too far from the frog, or on another layer
local function outOfReach(o)
  local g = game.g
  local p = g.player
  local oid = o.oid or ''
  if oid == 'notification' or oid == 'sign' or oid:find('pillar') then return false end
  local mx, my = g.mouse.x + g.camera.draw_x, g.mouse.y + g.camera.draw_y
  local dx, dy = mx - (p.x + 8), my - (p.y + 11)
  if dx * dx + dy * dy > 100 * 100 then return true end
  return o.layer ~= p.layer and oid ~= 'lift' and oid ~= 'void'
end

-- Auto Target's pick, after the game's hover pick and before it builds the
-- tooltip (so the tooltip is the target's): true when Auto Target is in
-- charge this step. A far / other-layer thing under the mouse doesn't count
-- as hovered then (her call, 2026-12-17), and there's no "can't be reached"
function IA.pick()
  local g = game.g
  IA.auto = nil
  if g.highlighted_obj and g.highlighted_obj.destroyed then g.highlighted_obj = nil end
  if g.gamepad or not core_cfg.auto_target or not g.camera or not IA.inWorld() then return false end
  if g.highlighted_obj and outOfReach(g.highlighted_obj) then
    g.highlighted_obj, tn.highlighted.obj = nil, nil
  end
  if g.highlighted_obj ~= nil or (love.mouse.isDown(1) and not IA.held) then return true end
  local p = g.player
  local eq = p:call('equipped').props.item or ''
  if PAD.placing(p, eq) then return true end
  local px, py = p.x + 8, p.y + 8
  local dx, dy = g.mouse.x + g.camera.draw_x - px, g.mouse.y + g.camera.draw_y - py
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 1 then return true end
  local o = PAD.aimTarget(px, py, dx / d, dy / d)
  if o then IA.auto, g.highlighted_obj = o, o end
  return true
end

-- any other press: the auto target isn't the game's highlight
function IA.hide()
  if IA.auto and game.g.highlighted_obj == IA.auto then game.g.highlighted_obj = nil end
end

-- Interact pressed: a left click on the hovered thing, or aimed at the auto target
-- True when it acted (a repeat of the held key counts: it's still Interact's)
function IA.press(token)
  local g = game.g
  if IA.held then return IA.held == token end
  if g.mouse.props.held or not IA.inWorld() then return false end
  local o = IA.auto or g.highlighted_obj
  if not o then return false end
  IA.held, IA.aimed = token, (o == IA.auto)
  IA.mouse('pressed')
  if IA.aimed and o.oid == 'lift' then o:call('click', o) end
  return true
end

-- a game window other than the inventory is open: a book, a dialogue, a
-- picker, a machine's / chest's / shop's / backpack's menu. The inventory is
-- a view toggle, not a menu (her call): Menu Back leaves it alone
local function menuWindowOpen()
  local g = game.g
  if g.game_state ~= 'GAME' or g.paused then return false end
  if g.book ~= nil then return true end
  local open = false
  tn.util.withObjs(function(o)
    if o.class == 'MENUOBJ' and o.menu and o.menu.is_open then open = true end
    if o.oid == 'picker' and o.is_open then open = true end
    if o.dialogue and o.dialogue.is_open then open = true end
  end)
  return open
end

-- hand the game one of its actions (it reads it as held for the call)
local function runGame(action)
  KEYS.force = { [action] = true }
  return U.with(function() KEYS.force = nil end, gameKeyFor, KEYS.orig_key, { [action] = true }, nil,
    'mudcow_action', 'mudcow_action', false)
end
KEYS.runGame = runGame
-- the game's Inventory toggle; once it's closed, a highlight left on the
-- player's own menus (the hotbar) is let go, as the game's own B does (on a
-- gamepad it kept the world's targeting off, 2026-12-17)
local function toggleInventory()
  runGame('INVENTORY')
  local g, p = game.g, game.g.player
  if not p or (p.menu and p.menu.is_open) then return end
  local hm = g.highlighted_menu
  local um = g.highlighted_ui and g.highlighted_ui.getMenu and g.highlighted_ui:getMenu()
  local mine = { [p.menu or 0] = true, [p.utility or 0] = true, [p.minimenu or 0] = true, [p.utility_alt or 0] = true }
  if (hm and mine[hm]) or (um and mine[um]) then
    g.highlighted_menu, g.highlighted_ui = nil, nil
  end
end
KEYS.toggleInventory = toggleInventory
-- out in the game, not paused, no console
local function playing()
  local g = game.g
  return g.game_state == 'GAME' and not g.paused and g.player ~= nil and (g.console or '') == ''
end
KEYS.playing = playing
local function book(n)
  return function(token)
    local p = game.g.player
    -- Gamepad Book Navigation = Book Bar: the d-pad doesn't open books
    if core_cfg.pad_books == 'bookbar' and token == ACT.pad('book' .. n) then return false end
    if not playing() or p.props.intro or p.props.dreaming then return false end
    game.ui.openBooks('book' .. n)
    return true
  end
end

-- (step 4) the slot under the mouse / a key: its click as the game's mouse
-- button (1 left, 2 right, 3 middle)
local function hoveredSlot()
  local u = game.g.highlighted_ui
  if game.g.game_state ~= 'GAME' or game.g.paused or not u or u.type ~= 'slot' or not u.scripts or not u.scripts.click then return nil end
  return u
end
local function isPocket(item)
  local def = item and item ~= '' and game.g.dictionary[item]
  return def and def.pocket and true or false
end
-- the slot's click with the game's button; nopocket: a backpack is an item
-- like any other (right click picks it up instead of opening it)
-- (on a gamepad the game's slot reads a held X as Quick Move: hidden here,
-- Quick Move is its own action now, read through SHIFT)
local function slotClick(u, btn, nopocket)
  local def = nopocket and isPocket(u.props.item) and game.g.dictionary[u.props.item]
  local p = def and def.pocket
  local j = game.g.joystick
  if def then def.pocket = nil end
  if j then
    game.g.joystick = setmetatable({ isGamepadDown = function() return false end }, { __index = function(_, k)
      local v = j[k]
      if type(v) == 'function' then return function(_, ...) return v(j, ...) end end
      return v
    end })
  end
  return U.with(function()
    if def then def.pocket = p end
    game.g.joystick = j
  end, u.scripts.click, u, btn)
end
-- Quick Move All But One: the stack moves as a quick move, one stays
local function quickMoveAllButOne(u)
  local item, count = u.props.item, u.props.count or 0
  if item == '' then return end
  local def = game.g.dictionary[item]
  if (def and def.singular) or count <= 1 then return end
  local stats = tn.util.copy(u.props.stats)
  u:call('set', item, count - 1, stats)
  KEYS.force = { SHIFT = true }
  U.with(function() KEYS.force = nil end, u.scripts.click, u, 1)
  if u.props.item == '' then u:call('set', item, 1, stats)
  elseif u.props.item == item then u:call('incr', 1, item) end
end
local function anyDown(id)
  if game.g.gamepad then return PAD.isDown(ACT.pad(id)) end
  local k1, k2 = ACT.keys(id)
  return tokenDown(k1) or tokenDown(k2)
end
KEYS.anyDown = anyDown
local function hotbar(step)
  return function()
    local p = game.g.player
    if game.g.game_state ~= 'GAME' or game.g.paused or not p or (game.g.console or '') ~= '' then return false end
    local h = (p.props.highlighted or 1) + step
    if h > 10 then h = 1 elseif h < 1 then h = 10 end
    p.props.highlighted = h
    return true
  end
end

-- Core's actions: [ACT id] = function(token) that acts and returns true, or
-- returns false when it can't act now (the press goes on to the next action)
KEYS.ACTS = {
  hop = function(token) return KEYS.HOP.press(token, 'hop') end,
  -- Menu Back: the open system menu's Back button, else closes the open
  -- game window (the game's Close Menu/s there: the book, the hovered window
  -- or all of them; the inventory stays); never the pause menu
  back = function()
    if game.g.remap ~= nil then return false end
    if KEYS.back() then return true end
    local esc = primaryOf('ESCAPE')
    local open = menuWindowOpen()
    if open and esc ~= '' and KEYS.orig_key then
      gameKeyFor(KEYS.orig_key, { ESCAPE = true }, nil, esc, esc, false)
      return true
    end
    -- Back also closes the inventory (her call, 2026-12-17)
    local p = game.g.player
    if not open and playing() and p and p.menu and p.menu.is_open then
      toggleInventory()
      return true
    end
    return false
  end,
  proceed = function() return KEYS.proceed() end,
  interact = function(token) return IA.press(token) end,
  quickstack = function() return CTRL.quickstack() end,
  -- right click goes on to the game (it may drop / place first); when it
  -- eats, the Tongue's press starts there (wrapEat)
  tongue = function(token) return token ~= 'mouse2' and KEYS.HOP.press(token, 'tongue') end,
  photo = function()
    if game.g.game_state ~= 'GAME' or game.g.paused then return false end
    PAD.togglePhoto()
    return true
  end,
  -- (step 3) the game's own actions
  inventory = function()
    if not playing() then return false end
    toggleInventory()
    return true
  end,
  ribbit = function(token) return KEYS.HOP.press(token, 'croak') end,
  -- Set Target Menu: the hovered window becomes where quick moves go
  target = function()
    local m = game.g.highlighted_menu
    if not playing() or m == nil then return false end
    game.ui.setTarget(m)
    return true
  end,
  trash = function()
    local u = game.g.highlighted_ui
    if not playing() or not u or u.type ~= 'slot' or not game.g.player.menu.is_open then return false end
    runGame('TRASH')
    return true
  end,
  -- held: the game respawns after a few ticks of it held (input.held)
  respawn = function() return playing() end,
  book1 = book(1), book2 = book(2), book3 = book(3), book4 = book(4),
  -- (step 4) the interface actions
  -- Select on a slot is the game's own left click; with Quick Move All But
  -- One held it moves all but one
  pickup = function()
    local u = hoveredSlot()
    if not u or not anyDown('quickmoveall') then return false end
    quickMoveAllButOne(u)
    return true
  end,
  pickhalf = function()
    local u = hoveredSlot()
    if not u then return false end
    slotClick(u, 2, true)
    return true
  end,
  sort = function()
    local u = hoveredSlot()
    if not u or u.props.item ~= '' then return false end
    slotClick(u, 3)
    return true
  end,
  gather = function()
    local u = hoveredSlot()
    if not u or u.props.item == '' then return false end
    slotClick(u, 3)
    return true
  end,
  useitem = function()
    local u = hoveredSlot()
    if not u or not isPocket(u.props.item) then return false end
    game.ui.openBindex(u)
    return true
  end,
  clearpick = function()
    local u = game.g.highlighted_ui
    if not u or u.type ~= 'pick' or not u.scripts or not u.scripts.click then return false end
    U.clickUI(u, 2)
    return true
  end,
  menuhelp = function()
    local m = game.g.highlighted_menu
    local b = m and m.help_button
    if not b or not b.scripts or not b.scripts.click then return false end
    U.clickUI(b)
    return true
  end,
  hotbarl = hotbar(-1), hotbarr = hotbar(1),
}

-- (step 4) a mouse press over a slot or a pick: the interface actions decide.
-- Right / middle / extra buttons never reach the game's own slot code (the
-- game's right click opened backpacks, its middle click gathered); the left
-- one does unless an action took it. True when the press is used up
function KEYS.slotPress(btn)
  local u = game.g.highlighted_ui
  if PAD.busy or game.g.game_state ~= 'GAME' or game.g.paused or not u then return false end
  if u.type ~= 'slot' and not (u.type == 'pick' and btn ~= 1) then return false end
  local acted = KEYS.dispatch('mouse' .. tostring(btn))
  return acted or btn ~= 1
end

-- the game's input table follows ACT for the actions Core runs: their main
-- key (shown and edited by the game's own Keybinds buttons until step 6: an
-- edit there goes into ACT). Escape is locked (Pause / Menu Close)
local synced = {}
function KEYS.syncConfig()
  local cfg = game.g.input and game.g.input.config
  if not cfg or game.g.remap ~= nil then return end
  for action, id in pairs(GAME_ACT) do
    local c = cfg[action]
    if c then
      local k1 = (ACT.keys(id))
      if synced[action] ~= nil and c[1] ~= synced[action] then
        ACT.setKey(id, 1, c[1])
        k1 = c[1]
      end
      c[1], synced[action] = k1, k1
    end
  end
  if cfg.ESCAPE then cfg.ESCAPE[1] = 'escape' end
end
-- every keyboard bind back to its default (Keybinds' Reset Mappings)
function KEYS.resetKeys()
  ACT.resetKeys()
  synced = {}
  KEYS.syncConfig()
end
function KEYS.resetGameActs()
  for _, id in pairs(GAME_ACT) do ACT.reset(id) end
  synced = {}
  KEYS.syncConfig()
end

-- the actions on a key / mouse button, in priority order (menu, then gameplay
-- or interface: interface first while a menu or UI is hovered); the first
-- that acts takes the press. True when one did
function KEYS.dispatch(token)
  local g = game.g
  local hovered = g.highlighted_menu ~= nil or g.highlighted_ui ~= nil
  for _, t in ipairs(ACT.boundTo('key', token, hovered)) do
    local h = KEYS.ACTS[t.id]
    if h and h(token) then return true end
  end
  return false
end

-- a left press while Interact holds the auto target (its first press and the
-- game's retriggers): the cursor is on the target for the call (reach, errors)
function IA.aimedPress(fn, ...)
  local g = game.g
  local o = IA.auto
  if not o or o.destroyed then return nil end   -- nothing there now: a held Interact does nothing
  local m, cam = g.mouse, g.camera
  local ox, oy, prev = m.x, m.y, g.highlighted_obj
  m.x = math.floor(o.x + o.bbox.l + o.bbox.w / 2 - cam.draw_x)
  m.y = math.floor(o.y + o.bbox.t + o.bbox.h / 2 - cam.draw_y)
  g.highlighted_obj = o
  m:call('error')
  -- (a target the press removed, a chopped tree, isn't put back: the game
  -- would keep drawing it highlighted)
  return U.with(function()
    m.x, m.y = ox, oy
    g.highlighted_obj = (prev and not prev.destroyed) and prev or nil
  end, fn, ...)
end

local function patchEvents()
  -- keys
  local orig_key = game.event.key
  KEYS.orig_key = orig_key
  game.event.key = function(k, s, r)
    PAD.keyboard()
    IA.hide()
    if binding then
      if k == 'escape' then
        binding = nil
      elseif RESERVED[k] then
        flash[type(binding) == 'table' and (binding.id .. ':' .. binding.n) or binding] = 0.6
        binding = nil
      else
        tryBind(k)
      end
      return nil
    end
    -- a key for a row of the Settings window (a mod's key, the Gamepad tab)
    if SET.keyWait(k) then return nil end
    -- the Settings window's tab keys (Previous / Next Tab, Subtab)
    if SET.tabKey and SET.tabKey(k) then return nil end
    -- Back's system menus first (the title screen too); on the title screen
    -- Escape (Pause / Menu Close, locked) closes them the same way
    -- (typing the frog's name on New Game: a key that types goes to the name)
    local naming = KEYS.namingKey(k)
    if not naming and (ACT.isKey('back', k) or (k == 'escape' and game.g.game_state ~= 'GAME'))
      and game.g.remap == nil and KEYS.back() then return nil end
    -- Proceed on the title screen (New Game's Wake Up): the dispatcher below
    -- only runs in game
    if not naming and game.g.game_state ~= 'GAME' and game.g.remap == nil and ACT.isKey('proceed', k)
      and KEYS.proceed() then return nil end
    local typing = (game.g.console or '') ~= '' or game.g.remap ~= nil or game.g.game_state ~= 'GAME'
      or (game.g.highlighted_menu and game.g.highlighted_menu.inst
          and (game.g.highlighted_menu.inst.oid == 'sign2' or game.g.highlighted_menu.inst.oid == 'postit'))
    if typing then return CTRL.gameKey(orig_key, k, s, r) end
    -- Core's actions on this key (menu first): the first that acts takes it
    if KEYS.dispatch(k) then return nil end
    -- Esc also leaves photo mode
    if game.g.dev_photo_mode and k == 'escape' then
      U.setPhotoMode(false)
      return nil
    end
    -- Close Menu/s while paused (the pause menu or a system menu from it):
    -- close them all and resume. The game's own Escape there closed the menu
    -- under the mouse and left the game paused with no menu and no HUD
    if (k == primaryOf('ESCAPE') or k == binds.ESCAPE) and game.g.game_state == 'GAME' and game.g.paused then
      game.g.audio:call('play', 'click')
      PAUSE.closeAll()
      return nil
    end
    -- Close Menu/s with a game window open: only it
    if (k == primaryOf('ESCAPE') or k == binds.ESCAPE) and gameWindowOpen() then
      return gameKeyFor(orig_key, { ESCAPE = true }, nil, k, s, r)
    end
    -- the key goes on to the game for its own actions (movement, Escape, the
    -- arrows, hotbar 1-0); the ones Core runs don't count. A second bind of
    -- one of its own actions goes on as that action's main key, once each
    local forward, except = {}, {}
    for action in pairs(GAME_ACT) do except[action] = true end
    for _, act in ipairs(ACTIONS) do
      local p = primaryOf(act)
      if binds[act] == k and p ~= '' and p ~= k then table.insert(forward, act); except[act] = true end
    end
    local res = gameKeyFor(orig_key, nil, except, k, s, r)
    for _, act in ipairs(forward) do gameKeyFor(orig_key, { [act] = true }, nil, primaryOf(act), s, r) end
    return res
  end

  -- mouse
  local orig_mouse = game.event.mouse
  local mouseRest
  game.event.mouse = function(mtype, x, y, btn, ...)
    if mtype == 'pressed' then PAD.keyboard() end
    if mtype == 'pressed' and btn == 1 and IA.held and IA.aimed then return IA.aimedPress(orig_mouse, mtype, x, y, btn, ...) end
    -- left click as Interact's bind (her default, 2026-12-17): only while Auto
    -- Target has a target (nothing hovered); otherwise the game's own click
    if mtype == 'pressed' and btn == 1 and IA.auto and not IA.held and ACT.isKey('interact', 'mouse1')
      and IA.press('mouse1') then
      blockEngineClick()
      return nil
    end
    -- any other press: the auto target isn't the game's highlight for it, and
    -- is put back after (the game re-presses a held button from its tick, mid
    -- step: hiding it till the next pick made it flicker, 2026-12-17)
    local o = IA.auto
    if mtype == 'pressed' and o and game.g.highlighted_obj == o then
      IA.hide()
      return U.with(function()
        if IA.auto == o and not o.destroyed and game.g.highlighted_obj == nil then game.g.highlighted_obj = o end
      end, mouseRest, mtype, x, y, btn, ...)
    end
    return mouseRest(mtype, x, y, btn, ...)
  end
  mouseRest = function(mtype, x, y, btn, ...)
    if menuMouse(mtype, btn) then return nil end
    -- paused (pause menu and its windows): no clicks on the world; the
    -- engine still clicks the menus' buttons after this
    if mtype == 'pressed' and PAUSE.worldBlocked() then
      tn.highlighted.obj = nil
      return nil
    end
    -- slots (and picks): the interface actions on this button
    if btn and mtype == 'pressed' and KEYS.slotPress(btn) then
      blockEngineClick()
      return nil
    end
    -- Core's actions on a mouse button (the left one is the locked Select);
    -- right click eats only while it is one of the Tongue's binds
    if btn and btn >= 2 and mtype == 'pressed' and game.g.game_state == 'GAME' then
      local token = 'mouse' .. tostring(btn)
      if KEYS.dispatch(token) then return nil end
      if btn == 2 and not ACT.isKey('tongue', 'mouse2') then
        wrapEat()
        block_rclick_eat = true
        return U.with(function() block_rclick_eat = false end, orig_mouse, mtype, x, y, btn, ...)
      end
      if btn == 2 then
        wrapEat()
        KEYS.rclick_tongue = true
        return U.with(function() KEYS.rclick_tongue = false end, orig_mouse, mtype, x, y, btn, ...)
      end
    end
    -- extra mouse buttons bound to an action behave like that action's key
    if btn and btn >= 3 then
      local token = 'mouse' .. tostring(btn)
      local used = false
      for _, act in ipairs(ACTIONS) do
        if binds[act] == token then
          used = true
          local p = primaryOf(act)
          if mtype == 'pressed' and p ~= '' then gameKeyFor(orig_key, { [act] = true }, nil, p, p, false) end
        end
      end
      if used then return nil end
    end
    return orig_mouse(mtype, x, y, btn, ...)
  end
end

----------------------------------------------------------------------------
-- the Keybinds tab's slots (drawn by SET): a slot waits for a key or mouse
-- button for one of an action's two binds
----------------------------------------------------------------------------
CTRL = {}
-- stop any rebind waiting for a key
function CTRL.cancelRebind()
  binding = nil
  game.g.remap = nil
end
-- wait for a key / mouse button for action id's keyboard bind n (1 or 2)
function KEYS.waitKey(id, n)
  PAD.wait = nil
  binding = { id = id, n = n }
end
-- a slot's look: 'wait' while it waits, 'error' after a reserved key
function KEYS.keyState(id, n)
  if type(binding) == 'table' and binding.id == id and binding.n == n then return 'wait' end
  if flash[id .. ':' .. n] then return 'error' end
  return nil
end

-- Quickstack: the game quick-stores into crates nearby when Set Target Menu is
-- pressed with nothing under the mouse. That call is blocked while the game
-- handles a key, and Quickstack's own key does it instead (same rule: nothing
-- hovered), so the two can have different keys or share one.
function CTRL.gameKey(fn, ...)
  CTRL.block_qs = true
  return U.with(function() CTRL.block_qs = false end, fn, ...)
end
-- true when it acted (nothing hovered, out in the world)
function CTRL.quickstack()
  local store = CTRL.quickStore
  if not store or game.g.game_state ~= 'GAME' or game.g.paused or not game.g.player then return false end
  if game.g.highlighted_menu ~= nil or game.g.highlighted_ui ~= nil then return false end
  tn.util.withObjs(function(crate)
    if (crate.oid:find('crate') == 1 or crate.oid:find('box') == 1 or (crate.oid == 'dreamcrate' and crate.props.connected))
    and tn.util.distance(game.g.player.x, game.g.player.y, crate.x, crate.y) <= 96 then
      store(crate)
    end
  end)
  return true
end
function CTRL.patchQuickStore()
  if CTRL.quickStore or not (game.ui and game.ui.quickStore) then return end
  CTRL.quickStore = game.ui.quickStore
  game.ui.quickStore = function(...)
    if CTRL.block_qs then return nil end
    return CTRL.quickStore(...)
  end
end
-- while a slot waits: another mouse button binds it, a left click cancels
-- (on a slot it then waits again)
menuMouse = function(mtype, btn)
  if mtype ~= 'pressed' or type(binding) ~= 'table' then return false end
  if btn and btn >= 2 then
    blockEngineClick()
    tryBind('mouse' .. tostring(btn))
    return true
  end
  binding = nil
  return false
end

-- is a key slot waiting for a key
function KEYS.waiting() return binding ~= nil end
-- set one of Core's key binds (the tests; nil = its default)
function KEYS.setBind(act, key)
  local sa = SLOT_ACT[act]
  if sa then ACT.setKey(sa[1], sa[2], key) else binds[act] = key end
end

----------------------------------------------------------------------------
-- the game's own glyphs drawn as hers (GLYPH), showing the current binds:
-- its keycaps and gamepad buttons, wherever it draws them, and the
-- <sp_key_...> tags in its texts (tooltips, books, notifications)
----------------------------------------------------------------------------

-- the game's texts were written for its default keys: which action each means
local KEY_TAG = { e = 'INVENTORY', q = 'TARGET', r = 'RESPAWN', g = 'BOOK1', f = 'BOOK2', n = 'BOOK3', m = 'BOOK4',
  w = 'UP', a = 'LEFT', s = 'DOWN', d = 'RIGHT', escape = 'ESCAPE', shift = 'SHIFT', space = 'SPACE', delete = 'TRASH',
  up = 'ARROW_UP', down = 'ARROW_DOWN', left = 'ARROW_LEFT', right = 'ARROW_RIGHT', mouseright = 'TONGUE_MAIN' }
local KEY_LITERAL = { mouseleft = 'mouse1', mousemiddle = 'mouse3', ['1'] = '1', ['9'] = '9' }
-- on a gamepad the game turns those tags into its buttons (convertKeys); these
-- become the gamepad job's bound button instead
local KEY_JOB = { e = 'inventory', q = 'quickstore', escape = 'close', g = 'book1', f = 'book2', n = 'book3', m = 'book4',
  space = 'ribbit', mouseleft = 'interact', mouseright = 'eat', delete = 'trash', ['9'] = 'hotbarl', mousemiddle = 'hotbarr',
  shift = 'tooltips' }

local function keyToken(k)
  local act = KEY_TAG[k]
  if act then
    local v = (act == 'TONGUE_MAIN') and mainOf('tongue') or primaryOf(act)
    if v ~= '' then return v end
  end
  return KEY_LITERAL[k] or k
end

-- [game sprite id] = { kind, token(), centre = its own size (direct draws:
-- ours sits centred where the game's was), mini = d-pad direction }
local GAME_GLYPH = {}
local function bound(job) return function() return PAD.bindOf(job) end end
local function literal(b) return function() return b end end
-- the gamepad help list (top left, with a menu open: the player's gui_tl
-- draw) means the menu's jobs: A / B are the fixed menu buttons, its Y Menu
-- Help (Place One while holding something: Pick Up Half), its X Quick Move,
-- its stick clicks Trash and Sort / Gather: each shows the action's bound
-- button. Elsewhere the stick icon means turning the stick.
local in_help = false
local HELP = {
  a = literal('a'), b = literal('b'), x = bound('quickmove'),
  y = function() return PAD.bindOf((game.g.hand and game.g.hand.props.item ~= '') and 'pickhalf' or 'menuhelp') end,
  lstick = bound('trash'), rstick = bound('sort'),
}
local function patchHelpList()
  local tl = game.g.player and game.g.player.gui_tl
  if not tl or not tl.scripts or tl.mudcow_help then return end
  tl.mudcow_help = true
  local draw = tl.scripts.draw
  tl.scripts.draw = function(...)
    in_help = true
    return U.with(function() in_help = false end, draw, ...)
  end
end

local function patchGameGlyphs()
  local sprites = tn.internals.sprites
  local function direct(id, kind, token, mini)
    local s = sprites[id]
    if not s then return end
    GAME_GLYPH[id] = { kind = kind, token = token, centre = { s.width or 0, s.height or 0 }, mini = mini }
  end
  local function help(id, fn) if GAME_GLYPH[id] then GAME_GLYPH[id].help = fn end end
  -- keycaps (in texts and drawn directly): left-aligned, the text makes room
  -- for our width (set each step: KEYS.step)
  for k in pairs(KEY_TAG) do GAME_GLYPH['sp_key_' .. k] = { kind = 'key', token = function() return keyToken(k) end } end
  for k in pairs(KEY_LITERAL) do GAME_GLYPH['sp_key_' .. k] = { kind = 'key', token = function() return keyToken(k) end } end
  -- the gamepad jobs' tags (made by convertKeys below)
  for job in pairs(PAD.JOB) do
    local id = 'sp_key_mudcow_' .. job
    tn.class.sprite:new(id, 'mudcow_glyphs', 3, 97, 11, 13, 1)
    GAME_GLYPH[id] = { kind = 'pad', token = bound(job) }
  end
  -- the game's gamepad buttons, drawn directly: the job's bound button
  for t = 1, 4 do
    direct('sp_gp_a' .. t, 'pad', bound('interact'))
    direct('sp_gp_b' .. t, 'pad', bound('close'))
    direct('sp_gp_y' .. t, 'pad', bound('quickstore'))
    direct('sp_gp_x' .. t, 'pad', literal('x'))
    direct('sp_gp_start' .. t, 'pad', bound('inventory'))
    direct('sp_gp_back' .. t, 'pad', bound('pause'))
    direct('sp_gp_leftshoulder' .. t, 'pad', bound('hotbarl'))
    direct('sp_gp_rightshoulder' .. t, 'pad', bound('hotbarr'))
    direct('sp_gp_lefttrigger' .. t, 'pad', literal('lefttrigger'))
    direct('sp_gp_righttrigger' .. t, 'pad', literal('righttrigger'))
  end
  for dir, job in pairs({ top = 'book1', left = 'book2', right = 'book3', down = 'book4' }) do
    direct('sp_gp_dp' .. dir, 'pad', bound(job))
    local d = (dir == 'top') and 'up' or dir
    direct('sp_gp_dp' .. d .. '_mini', 'pad', bound(job), true)
  end
  direct('sp_gp_dp', 'pad', literal('dpad'))
  direct('sp_gp_lstick', 'pad', literal('lstick'))
  direct('sp_gp_rstick', 'pad', literal('rstick'))
  for t = 1, 4 do for _, b in ipairs({ 'a', 'b', 'x', 'y' }) do help('sp_gp_' .. b .. t, HELP[b]) end end
  help('sp_gp_lstick', HELP.lstick)
  help('sp_gp_rstick', HELP.rstick)

  local draw = tn.draw.sprite
  tn.draw.sprite = function(id, frame, x, y, ...)
    -- a sprite whose hover is her outline: its "frame 2" is it plus the outline
    local over = U.HOVER[id]
    if over and frame == 2 then
      draw(id, 1, x, y, ...)
      return draw(over, 1, x, y, ...)
    end
    -- a charged tongue: stretched and turned towards its aim
    if id == 'sp_player_tongue' and KEYS.HOP.shot then
      local _, sx = ...
      if KEYS.HOP.drawTongue(draw, x, y, sx) then return end
    end
    local g = GAME_GLYPH[id]
    if not g or not x then return draw(id, frame, x, y, ...) end
    local token = ((in_help and g.help) or g.token)()
    -- a d-pad direction under the books: her mini d-pad
    local dir = g.mini and token and token:match('^dp(%a+)$')
    if dir and tn.internals.sprites['sp_mudcow_gp_dp' .. dir .. '_mini'] then
      return draw('sp_mudcow_gp_dp' .. dir .. '_mini', 1, x, y)
    end
    local w, h = GLYPH.box(g.kind, token)
    if g.centre then
      GLYPH.draw(g.kind, token, x + math.floor((g.centre[1] - w) / 2), y + math.floor((g.centre[2] - h) / 2))
    else
      GLYPH.draw(g.kind, token, x - 1, y - 1)
    end
  end

  if game.ui and game.ui.convertKeys then
    local convert = game.ui.convertKeys
    game.ui.convertKeys = function(text)
      if type(text) == 'string' then
        text = text:gsub('<sp_key_(%w+)>', function(k)
          if KEY_JOB[k] then return '<sp_key_mudcow_' .. KEY_JOB[k] .. '>' end
        end)
      end
      return convert(text)
    end
  end
end

-- texts make room for a tag by its sprite's width: ours, for the bind it shows now
local function stepGameGlyphs()
  for id, g in pairs(GAME_GLYPH) do
    if not g.centre then
      local s = tn.internals.sprites[id]
      if s then s.width = GLYPH.box(g.kind, g.token()) - 2 end
    end
  end
end

----------------------------------------------------------------------------
-- Proceed and Back on buttons (her practice): a button marked
-- ui.mudcow_prompt = 'proceed' or 'back' shows its keycap / glyph inside on
-- the left (the label moves right), and stays as it is on a gamepad. Proceed
-- (E / X) presses the open window's Proceed button; Back is the game's own
-- (Escape / B). Core marks the vendors' and the Crafting Bench's Trade, the
-- quest book's Next / Claim and the Back buttons; other mods mark theirs.
----------------------------------------------------------------------------

local function promptToken(kind)
  if game.g.gamepad then
    return 'pad', (kind == 'proceed') and PAD.bindOf('proceed') or 'b'
  end
  return 'key', (kind == 'proceed') and proceedMain() or backMain()
end

-- Buttons (her system, 2026-12-13): every button Core draws is one 9-slice
-- base (3 x 3 corners, a 1 x 1 middle; a clear ring round it where the hover
-- frame's white outline goes) in three colours: border, body, corner shade.
-- A style is just those colours (taken from the game's own buttons); an
-- invalid button is red. The base is her sp_mudcow_button (no ring: her
-- hover outline sp_mudcow_button_hover goes round it), in her keycap colours.
-- A style's colours come from the game button it replaces (her rule).
local BUTTON = {}
KEYS.BUTTON = BUTTON
local C = GLYPH.rgb
BUTTON.BASE = { sprite = 'sp_mudcow_button', hover = 'sp_mudcow_button_hover', corner = 3,
  colours = { C('203036'), C('405B66'), C('30454D') } }   -- border, body, shade
BUTTON.STYLE = {
  slate = { awake = { C('203036'), C('375761'), C('30454D') }, dream = { C('101F2B'), C('30454D'), C('263940') } },
  teal = { awake = { C('203036'), C('5297A3'), C('426880') }, dream = { C('101F2B'), C('5297A3'), C('426880') } },
  green = { awake = { C('203036'), C('65A179'), C('4B8072') }, dream = { C('101F2B'), C('6C4991'), C('5D4187') } },
  invalid = { awake = { C('203036'), C('B65A70'), C('8C3B52') }, dream = { C('101F2B'), C('B65A70'), C('8C3B52') } },
}
BUTTON.PROMPT_H = 19     -- every button Core draws, prompt or not (they match: her call): a 13-tall keycap with a row of body above and below

local slice_quads = {}
local function sliceQuads(id)
  local spr = tn.internals.sprites[id]
  local q = spr and spr.frames and spr.frames[1]
  if not q or not q.getViewport then return nil end
  if slice_quads[id] then return slice_quads[id], spr.texture end
  local qx, qy, qw, qh = q:getViewport()
  local c = BUTTON.BASE.corner
  local mw, mh = qw - 2 * c, qh - 2 * c
  local t = {}
  for row, ry in ipairs({ { 0, c }, { c, mh }, { c + mh, c } }) do
    for col, cx in ipairs({ { 0, c }, { c, mw }, { c + mw, c } }) do
      t[row * 3 + col - 3] = love.graphics.newQuad(qx + cx[1], qy + ry[1], cx[2], ry[2], spr.texture)
    end
  end
  t.mw, t.mh = mw, mh
  slice_quads[id] = t
  return t, spr.texture
end

-- a sprite 9-sliced to w x h at x, y
local function drawSlice(id, x, y, w, h)
  local t, tex = sliceQuads(id)
  if not t then return end
  local c = BUTTON.BASE.corner
  local iw, ih = w - 2 * c, h - 2 * c
  local xs = { x, x + c, x + c + iw }
  local ys = { y, y + c, y + c + ih }
  local sx = { 1, iw / t.mw, 1 }
  local sy = { 1, ih / t.mh, 1 }
  for row = 1, 3 do
    for col = 1, 3 do
      love.graphics.draw(tex, t[row * 3 + col - 3], xs[col], ys[row], 0, sx[col], sy[row])
    end
  end
end

-- a button filling w x h at x, y (its outer pixel all round is where the
-- hover outline goes): style ('slate', 'teal', 'green'), hovered, valid
-- (false: red)
function BUTTON.draw(style, x, y, w, h, hover, valid)
  local world = (game.g.world == 'dream') and 'dream' or 'awake'
  local to = BUTTON.STYLE[(valid == false) and 'invalid' or style] or BUTTON.STYLE.slate
  GLYPH.recolour(BUTTON.BASE.colours, to[world], function() drawSlice(BUTTON.BASE.sprite, x + 1, y + 1, w - 2, h - 2) end)
  if hover then drawSlice(BUTTON.BASE.hover, x, y, w, h) end
end

-- a game / mod button drawn as one of ours: style, and a prompt ('proceed',
-- 'back' or nil) centred with its label. Prompt buttons are PROMPT_H tall
-- (her call: the keycap sits in the middle); the hover box matches.
function KEYS.adoptButton(ui, style, prompt)
  if not ui or not ui.scripts then return end
  ui.mudcow_prompt = prompt
  ui.mudcow_style = style or ui.mudcow_style or 'slate'
  if ui.mudcow_adopted then return end
  ui.mudcow_adopted = true
  local slice = ui.props and ui.props.slice
  local w = slice and (slice.width + 5) or ui.width or 68
  local h = slice and (slice.height + 5) or ui.height or 18
  ui.scripts.draw = function(self, x, y)
    local bh = math.max(h, BUTTON.PROMPT_H)
    if self.bbox then
      self.bbox.l, self.bbox.t, self.bbox.r, self.bbox.b, self.bbox.w, self.bbox.h = 0, 0, w - 1, bh - 1, w, bh
    end
    local hover = tn.highlighted.ui == self.id or game.g.highlighted_ui == self
    BUTTON.draw(self.mudcow_style, x, y, w, bh, hover, not (self.props and self.props.valid == false))
    -- the game's little decals on its menu buttons
    if self.type and self.type:find('home_') then
      local dy = y + math.ceil((bh - 11) / 2)   -- y + 4 on the game's 18-tall buttons
      tn.draw.sprite('sp_button_decal', hover and 2 or 1, x + 4, dy)
      tn.draw.sprite('sp_button_decal', hover and 4 or 3, x + w - 9, dy)
    end
    -- prompt and label centred together
    local label = self.props and self.props.label
    local text = label and game.g.locale and game.g.locale[label]
    local font = tn.internals.font_char_active
    local tw = (text and font and font.getWidth) and font:getWidth(text) or (text and #text * 6) or 0
    local gkind, token, gw, gh = nil, nil, 0, 0
    if self.mudcow_prompt then
      gkind, token = promptToken(self.mudcow_prompt)
      gw, gh = GLYPH.box(gkind, token)
    end
    local gap = (gw > 0 and text) and 4 or 0
    local left = x + math.floor((w - ((gw > 0 and gw - 2 or 0) + gap + tw)) / 2)
    if gkind then
      -- the art centred in the inside (ring + border each side)
      local art_top, art_h = GLYPH.artTop(gkind, token)
      GLYPH.draw(gkind, token, left - 1, y + 2 + math.floor((bh - 4 - art_h) / 2) - art_top)
    end
    if text then
      local colour = hover and game.g.colors.font_white or (self.props.color or game.g.colors.font_lgrey)
      tn.draw.text(text, left + (gw > 0 and gw - 2 or 0) + gap, y + math.floor(bh / 2) - 6, colour)
    end
  end
end

-- the prompt on a button (other mods use this): its style stays the game's
-- look for its kind (sprite buttons teal, sliced slate) unless given
function KEYS.markPrompt(ui, kind, style)
  if not ui then return end
  KEYS.adoptButton(ui, style or ui.mudcow_style or ((ui.props and ui.props.slice) and 'slate' or 'teal'), kind)
end

-- the open window's Proceed button: the quest book's, or any open menu's
local function proceedButton()
  local book = game.g.book
  if book and book.button_next and book.button_next.mudcow_prompt == 'proceed' then
    if book.button_next.visible ~= false then return book.button_next, book end
  end
  local found, fmenu = nil, nil
  if tn.util.withMenus then
    tn.util.withMenus(function(m)
      if found or not m.is_open then return end
      for _, u in ipairs(m.ui or {}) do
        if u.mudcow_prompt == 'proceed' and u.visible ~= false and not u.destroyed then found, fmenu = u, m; return end
      end
    end)
  end
  return found, fmenu
end

-- New Game's name box highlighted (the game types into it) and k types a
-- character: the key is the name's, not Back's / Proceed's
function KEYS.namingKey(k)
  local c = game.g.controller and game.g.controller.props
  local new = c and c.new
  if game.g.game_state ~= 'HOME' or not (new and new.is_open and new.input) then return false end
  if game.g.highlighted_ui ~= new.input then return false end
  return #k == 1 or k == 'space'
end

-- press the open window's Proceed button (when it can be pressed); true when
-- there is one, so the key / button does nothing else there
function KEYS.proceed()
  local b, m = proceedButton()
  if not b then return false end
  if b.props and b.props.valid ~= false then b:call('click', b, m) end
  return true
end

-- the quest book: its Next / Claim button stays on a gamepad (the game hid
-- it and wrote "Ready (X)" in its place)
local function patchBook()
  local book = game.g.book
  if not book or book.props.oid ~= 'book1' or not book.button_next or book.mudcow_proceed then return end
  book.mudcow_proceed = true
  KEYS.markPrompt(book.button_next, 'proceed', 'green')
  local function keyboardVisibility(self)
    local cp = self.props.current_progress
    local vis = (not cp) or (not cp.complete)
    if self.props.current_category and self.props.current_category.props.key == 1 then vis = false end
    self.button_next.visible = vis
  end
  local display = book.scripts.display
  if display then
    book.scripts.display = function(self, ...)
      local res = display(self, ...)
      if game.g.gamepad then keyboardVisibility(self) end
      return res
    end
  end
  local draw = book.scripts.draw
  if draw then
    book.scripts.draw = function(self, ...)
      local pad = game.g.gamepad
      game.g.gamepad = false
      return U.with(function() game.g.gamepad = pad end, draw, self, ...)
    end
  end
  if game.g.gamepad then keyboardVisibility(book) end
end

-- Back (keyboard; B on a gamepad, fixed): presses the open system menu's
-- Back button (Core's Settings window, Keybinds, Achievements, Modding, the
-- save slots, New Game), or resumes from the pause menu. True when it did
local BACK_MENUS = { 'controls', 'achievements', 'modding', 'files', 'new' }
-- a game menu's Back button: .back, or .back_button (the save slots, New Game)
function KEYS.backOf(m) return m and (m.back or m.back_button) end
function KEYS.back()
  if game.g.remap ~= nil or binding then return false end
  local function press(b)
    if not b or b.visible == false or not (b.scripts and b.scripts.click) then return false end
    U.clickUI(b, 1)
    return true
  end
  if SET.backButton and press(SET.backButton()) then return true end
  local c = game.g.controller and game.g.controller.props
  for _, name in ipairs(BACK_MENUS) do
    local m = c and c[name]
    if m and m.is_open and press(KEYS.backOf(m)) then return true end
  end
  -- the pause menu isn't Back's (her call): Close Menu/s or Resume closes it
  return false
end

-- the Back buttons of the game's menus (Core's own Settings marks its own)
local function markBacks()
  local c = game.g.controller and game.g.controller.props
  if not c then return end
  -- New Game's Wake Up is its Proceed (her call, 2026-12-17)
  if c.new and c.new.start and not c.new.start.mudcow_prompt then KEYS.markPrompt(c.new.start, 'proceed') end
  for _, name in ipairs({ 'controls', 'achievements', 'modding', 'a11y', 'settings', 'files', 'new' }) do
    local b = KEYS.backOf(c[name])
    if b and not b.mudcow_prompt then KEYS.markPrompt(b, 'back') end
  end
  if c.controls and c.controls.reset then KEYS.adoptButton(c.controls.reset, 'slate') end
end

-- the game's own gamepad defaults (ev_load, 1.4.1): what the game's settings
-- file gets instead of a trigger (the game alone reads a trigger as a button
-- and crashes; her call, 2026-12-17: the file stays safe without Core)
KEYS.GAME_PAD_DEFAULT = {
  UP = 'leftyu', DOWN = 'leftyd', LEFT = 'leftxl', RIGHT = 'leftxr', INVENTORY = 'start',
  TARGET = '', RESPAWN = '', BOOK1 = 'dpup', BOOK2 = 'dpleft', BOOK3 = 'dpdown', BOOK4 = 'dpright',
  ESCAPE = 'b', SHIFT = 'leftshoulder', TRASH = '', ARROW_UP = 'rightyu', ARROW_DOWN = 'rightyd',
  ARROW_LEFT = 'rightxl', ARROW_RIGHT = 'rightxr', SPACE = '',
}
local TRIGGER = { triggerleft = true, triggerright = true }
function KEYS.patchSaveSettings()
  local w = game.world
  if not w or not w.saveSettings or w.mudcow_safe_save then return end
  w.mudcow_safe_save = true
  local orig = w.saveSettings
  w.saveSettings = function(...)
    local cfg = game.g.input and game.g.input.config
    local swapped = {}
    if cfg then
      for key, map in pairs(cfg) do
        if type(map) == 'table' and TRIGGER[map[2]] then
          swapped[key] = map[2]
          map[2] = KEYS.GAME_PAD_DEFAULT[key] or ''
        end
      end
    end
    return U.with(function()
      for key, v in pairs(swapped) do cfg[key][2] = v end
    end, orig, ...)
  end
end

function KEYS.load()
  KEYS.patchSaveSettings()
  -- (the old second binds, dual_binds.json, aren't read: her call, every
  -- bind back to the new defaults; the binds live in ACT)
  patchInput()
  patchEvents()
  -- the wheel moves the hotbar (the game's, with its Hotbar Scroll setting)
  -- only while it is one of Hotbar Left / Right's binds
  local orig_scroll = game.event.scroll
  if orig_scroll then
    game.event.scroll = function(px, py, ...)
      -- a Keybinds slot waiting: the wheel binds it
      if type(binding) == 'table' then
        tryBind('wheel')
        return nil
      end
      -- Core's Settings window: the wheel (and the right stick) scrolls its list
      if SET.wheel and SET.wheel(py) then return nil end
      local p = game.g.player
      if game.g.gamepad or game.g.book ~= nil or not p or ACT.isKey('hotbarl', 'wheel') or ACT.isKey('hotbarr', 'wheel') then
        return orig_scroll(px, py, ...)
      end
      local h = p.props.highlighted
      return U.with(function() p.props.highlighted = h end, orig_scroll, px, py, ...)
    end
  end
  -- the books open from Core's actions (and the book bar / gamepad, which
  -- name the book), never from the game's own key check
  local open_books = game.ui.openBooks
  if open_books then
    game.ui.openBooks = function(oid, ...)
      if oid == nil then return nil end
      return open_books(oid, ...)
    end
  end
  CTRL.patchQuickStore()
  patchGameGlyphs()
end

function KEYS.step(dt)
  KEYS.syncConfig()
  wrapEat()
  stepGameGlyphs()
  patchHelpList()     -- the player is made again when a save loads
  patchBook()
  markBacks()
  IA.step()
  for k, v in pairs(flash) do
    flash[k] = v - dt
    if flash[k] <= 0 then flash[k] = nil end
  end
end

end -- KEYS

----------------------------------------------------------------------------
-- HOP: Hop, and the held Croak and Tongue (her design, 2026-12-14 / 15;
-- docs/IDEAS.md "Hop", "Charged Croak and Tongue").
-- A tap does the plain action: Hop hops the way you're moving (standing
-- still: in place, free), Croak and Tongue are the game's own, free. Held
-- 0.25 s or more the frog stops and charges (Hop crouches, Croak holds its
-- croak, Tongue opens its mouth); on release the charged one goes: Hop and
-- Tongue towards the mouse / the right stick (on the frog / the stick at
-- rest: cancelled), Croak all round. Charging grows the distance from
-- distance up to max_distance (Hop: how far, Croak: how far frogs hear it,
-- Tongue: how far the tongue reaches) and the price from cost by
-- charge_cost per second while the distance grows (it stops at max_distance:
-- the max price is derived, cost + charge_cost * (max_distance - distance) /
-- increase_rate, HOP.maxCost; her call, 2026-12-15). Hop's tap costs cost too. Without the hunger to pay: the
-- min_distance one, free, or (disable_if_no_resource) none (a Croak /
-- Tongue charge then does the plain one). Other mods change them in
--   game.g.mudcow.hop / .croak / .tongue = { cost, charge_cost,
--     disable_if_no_resource, distance, min_distance, max_distance,
--     increase_rate }
-- (px; increase_rate px per second held, charge_cost hunger per second).
-- Hop moves like the game's lily pad hop (the same curve, speed, crouch and
-- pose; no landing sound), done by Core itself (her call, 2026-12-15).
----------------------------------------------------------------------------
do
local HOP = { HOLD = 0.25, state = nil }
KEYS.HOP = HOP
local BASE = { cost = 5, charge_cost = 0, disable_if_no_resource = false, increase_rate = 32 }
local DEFAULTS = {
  hop = { cost = 10, charge_cost = 2, distance = 32, min_distance = 16, max_distance = 48, increase_rate = 8 },
  croak = { distance = 64, min_distance = 32, max_distance = 80, increase_rate = 8 },   -- the game's croak: 64
  tongue = { cost = 0, distance = 16, min_distance = 16, max_distance = 24, increase_rate = 8 },
}
-- an action's shared table, its missing fields filled in
function HOP.cfg(kind)
  kind = kind or 'hop'
  local c = U.shared(kind)
  for k, v in pairs(BASE) do if type(c[k]) ~= type(v) then c[k] = DEFAULTS[kind][k] or v end end
  for k, v in pairs(DEFAULTS[kind]) do if type(c[k]) ~= type(v) then c[k] = v end end
  return c
end
-- how long charging grows the distance (s), and the price at full charge
function HOP.fullTime(c)
  if c.increase_rate <= 0 then return 0 end
  return math.max(0, (c.max_distance - c.distance) / c.increase_rate)
end
function HOP.maxCost(c)
  return c.cost + math.max(0, c.charge_cost) * HOP.fullTime(c)
end
-- the hop in the air: { curve, v (-0.5 .. 1, the game's curvev: below 0 =
-- crouching before take-off), x, y (where Core last put the frog) }
HOP.flight = nil
HOP.SPEED = 3   -- the game's lily pad hop: curvev + 3 per second
-- a charged tongue out: { ux, uy, len } while the game's nom lasts
HOP.shot = nil
HOP.REACH_R = 16   -- the game's tongue catches bugs this close to its tip

-- is (x, y) (the frog's position) in deep water, as the frog's own check
local function deepAt(x, y, layer)
  local col = game.collision
  local floor = col.getFloor(x + 8, y + 20, false, layer)
  local ground = col.getTile(x + 8, y + 20, layer)
  local def = game.g.dictionary[floor]
  if def and def.ignore ~= nil then ground, floor = def.ignore, '' end
  if ground ~= 'deep' or floor ~= '' then return false end
  return not (layer == 0 and col.checkIce(x + 8, y + 20) > 1)
end

-- where a hop of dist px in direction (ux, uy) lands: stepped 1 px at a
-- time the way walking moves (sliding along walls), stopping at a wall or
-- before deep water
function HOP.landing(p, ux, uy, dist)
  local col, map = game.collision, p.props.floor_map
  local x, y = p.x, p.y
  for _ = 1, math.floor(dist) do
    local nx = col.moveTileX(map, { x = x, y = y, bbox = p.bbox, oid = p.oid }, ux)
    local ny = col.moveTileY(map, { x = nx, y = y, bbox = p.bbox, oid = p.oid }, uy)
    if deepAt(nx, ny, p.layer) then break end
    if math.abs(nx - x) < 0.01 and math.abs(ny - y) < 0.01 then break end
    x, y = nx, ny
  end
  return x, y
end

-- the frog is free to act (the game's own reasons it can't walk)
local function free(p)
  local g = game.g
  if g.game_state ~= 'GAME' or g.paused or g.cutscene or (g.console or '') ~= '' or g.book ~= nil then return false end
  local pp = p.props
  if pp.intro or pp.dreaming or pp.hopping or pp.curve ~= nil or pp.on_lift ~= nil or pp.talking or pp.disco ~= nil
    or pp.sleeping or HOP.flight then return false end
  if g.gamepad and PAD.menuCtx() then return false end            -- the game freezes the frog there
  return true
end
local function hungry(p, c) return (p.props.hp or 0) < c.cost end

-- can the frog start a hop now
function HOP.can(p)
  if not free(p) then return false end
  local pp = p.props
  if pp.onpad ~= nil then return false end                       -- lily pads: the stones' own hop
  if pp.ground == 'deep' and not pp.on_ice then return false end  -- deep water
  local c = HOP.cfg('hop')
  if c.disable_if_no_resource and hungry(p, c) then return false end
  return true
end

local function down(st)
  if st.pad then return PAD.isDown(st.token) end
  return KEYS.tokenDown(st.token)
end

-- the plain (tapped) Croak and Tongue: the game's own
local function croakNow(radius)
  if not radius or radius == 64 then return KEYS.runGame('SPACE') end
  -- the game's croak reaches frogs closer than 64 px: scaled to radius
  local d = tn.util.distance
  tn.util.distance = function(...) return d(...) * 64 / radius end
  return U.with(function() tn.util.distance = d end, KEYS.runGame, 'SPACE')
end
local function eatNow()
  local p = game.g.player
  if p and p.props.nom == false and p.props.can_nom and not p.props.sleeping then
    HOP.shot = nil   -- the game's own tongue, drawn as the game's
    KEYS.real_eat = true
    U.with(function() KEYS.real_eat = false end, p.call, p, 'eat')
  end
end

-- a charged Tongue: the game's eat with its catch spot len px from the
-- frog's middle towards (ux, uy) (the game's: 13 px in front, 16 px round)
local function tongueAt(p, ux, uy, len)
  local pp = p.props
  if pp.nom ~= false or not pp.can_nom or pp.sleeping then return end
  local g = game.g
  local ground = game.collision.getTile(p.x + 8, p.y + 20, p.layer)
  if ground == 'deep' and pp.onpad == nil then return end
  local tx, ty = p.x + 8 + ux * len, p.y + 10 + uy * len
  local eat = false
  tn.util.withObjs(function(obj)
    if obj.oid:find('critter') == 1 and not obj.props.zen and not obj.destroyed
      and tn.util.distance(tx, ty, obj.x, obj.y) < HOP.REACH_R then
      local prog = g.progress.critters[obj.oid]
      if prog.eaten == 0 then game.class.notification:new('taste', obj.oid, obj.oid) end
      prog.eaten = prog.eaten + 1
      g.psystem_aobj:create('poof', obj.x + 2, obj.y, 20)
      local fx = game.class.fx:new(obj.x + 2, obj.y, 'sp_points_fake', 0.1, 3, nil)
      fx.props.vy = -0.3
      fx.props.text = '+' .. tostring(pp.nomc)
      pp.nomc = pp.nomc + 1
      if pp.nomc >= 50 then game.progress.unlockAchievement(67) end   -- eat 50 bugs in a row
      pp.hp = math.min(pp.hp + 30, pp.max_hp)
      p:alarm(5, 3)
      obj:destroy()
      eat = true
      game.progress.checkAction('use', 'tongue')
      game.progress.checkAction('eat', g.dictionary[obj.oid].taste)
    end
  end)
  if eat then g.audio:call('play', 'crunch') end
  pp.can_nom = false
  pp.nom = true
  p:alarm(2, 0.2)
  HOP.shot = { ux = ux, uy = uy, len = len }
end

-- launch: a hop from the frog's spot to (tx, ty) along the lily pad hop's curve
local function launch(p, tx, ty, crouch)
  if tx ~= p.x then
    p.scale_x = tx > p.x and 1 or -1
    p.scale_ox = p.scale_x == 1 and 0 or 16
  end
  local top = math.min(p.y, ty) - love.math.random(4, 8) - 10
  HOP.flight = { curve = love.math.newBezierCurve(p.x, p.y, (p.x + tx) / 2, top, tx, ty),
    v = crouch and -0.5 or 0, x = p.x, y = p.y }
  p.props.hopping = true
  p.props.sitting = false
  p.props.ovx, p.props.ovy = 0, 0   -- no ice slide afterwards
end

-- the direction on release after aiming: towards the mouse, or on a gamepad
-- the Movement stick for Hop (her call, 2026-12-17: the frog stands still
-- while aiming) and the right stick for Tongue (it walks while charging);
-- nil = cancelled (the cursor on the frog, Hop's stick at rest). A Tongue
-- with the right stick at rest goes the way the frog faces
local function aimDir(p, st)
  local g = game.g
  local dx, dy
  if st.pad then
    local j = g.joystick
    if not j then return nil end
    local s = st.kind == 'hop' and 'left' or 'right'
    dx, dy = j:getGamepadAxis(s .. 'x'), j:getGamepadAxis(s .. 'y')
    if math.sqrt(dx * dx + dy * dy) < 0.3 then
      if st.kind == 'tongue' then return (p.scale_x or 1) < 0 and -1 or 1, 0 end
      return nil
    end
  else
    if not g.camera then return nil end
    dx = g.mouse.x + g.camera.draw_x - (p.x + 8)
    dy = g.mouse.y + g.camera.draw_y - (p.y + 14)
    if math.sqrt(dx * dx + dy * dy) < 8 then return nil end
  end
  local d = math.sqrt(dx * dx + dy * dy)
  return dx / d, dy / d
end
HOP.aimDir = aimDir

local AIMED = { hop = true, tongue = true }
-- the frog stops and poses while charging these; Tongue charges while walking
-- (her call, 2026-12-17: no pose until the character update brings one)
local FROZEN = { hop = true, croak = true }
HOP.FROZEN = FROZEN
local POSE = { hop = 'sp_player_crouch', croak = 'sp_player_ribbet', tongue = 'sp_player_nom' }

-- an action pressed (its handler): true when it took the press
function HOP.press(token, kind)
  kind = kind or 'hop'
  if HOP.state then return HOP.state.token == token end   -- a key repeat, or while charging
  local p = game.g.player
  if not p then return false end
  if kind == 'hop' then
    if not HOP.can(p) then return false end
  elseif kind == 'croak' then
    if not KEYS.playing() then return false end
    -- busy (a hop, a lily pad, a menu): the game's own croak, at once
    if not free(p) or p.props.onpad ~= nil then croakNow() return true end
  else
    local g = game.g
    if g.game_state ~= 'GAME' or g.cutscene or g.paused then return false end
    if g.highlighted_menu ~= nil or g.highlighted_ui ~= nil or g.book ~= nil then return false end
    -- busy (a hop, a lily pad): the game's own tongue, at once
    if not free(p) or p.props.onpad ~= nil then eatNow() return true end
  end
  HOP.state = { token = token, kind = kind, pad = PAD.want == 'pad', t0 = love.timer.getTime() }
  return true
end

-- the frog stops charging: back to normal
local function stopAiming(p, st)
  if st and st.aiming and FROZEN[st.kind] and p then p.props.hopping = false end
end

-- how far and at what price a charged one goes after held seconds of
-- charging; nil = not at all (no hunger and disable_if_no_resource)
local function charged(p, c, held)
  local dist = math.max(c.distance, math.min(c.max_distance, c.distance + c.increase_rate * held))
  -- the price grows only while the distance does
  local price = c.cost + math.max(0, c.charge_cost) * math.max(0, math.min(held, HOP.fullTime(c)))
  if (p.props.hp or 0) >= price then
    p.props.hp = p.props.hp - price
    return dist
  end
  if c.disable_if_no_resource then return nil end
  return c.min_distance   -- too hungry: the short one, free
end

local function release(p, st, now)
  local kind = st.kind
  local c = HOP.cfg(kind)
  if not st.aiming then
    -- a tap: the plain one
    if kind == 'croak' then croakNow() return end
    if kind == 'tongue' then eatNow() return end
    local vx, vy = p.props.vx or 0, p.props.vy or 0
    if vx == 0 and vy == 0 then
      launch(p, p.x, p.y, true)   -- in place: free
      return
    end
    local d = math.sqrt(vx * vx + vy * vy)
    local dist = charged(p, c, 0)
    if not dist then return end
    local tx, ty = HOP.landing(p, vx / d, vy / d, dist)
    launch(p, tx, ty, true)
    return
  end
  local ux, uy
  if AIMED[kind] then
    ux, uy = aimDir(p, st)
    stopAiming(p, st)
    if not ux then return end   -- cancelled
  else
    stopAiming(p, st)
  end
  local dist = charged(p, c, now - st.t0 - HOP.HOLD)
  if kind == 'hop' then
    if not dist then return end
    local tx, ty = HOP.landing(p, ux, uy, dist)
    launch(p, tx, ty, false)
  elseif kind == 'croak' then
    croakNow(dist)   -- (no hunger: the plain one)
  else
    if not dist then eatNow() return end
    -- left or right only for now (her call, 2026-12-15: other directions
    -- need new frog sprites): the side the aim is on, straight out
    local side = (ux > 0 and 1) or (ux < 0 and -1) or (p.scale_x or 1)
    p.scale_x = side
    p.scale_ox = side == 1 and 0 or 16
    tongueAt(p, side, 0, dist)
  end
end

-- the ground's version of a pose, as the game picks its own (cl_player's
-- step): on algae (floor2 / floor3 outside) _algae, in mud _mud, in water
-- _water; only ribbet and nom have them (crouch and idle don't)
local GROUND_POSE = { sp_player_ribbet = true, sp_player_nom = true }
local function groundPose(self, spr)
  if not GROUND_POSE[spr] then return spr end
  local pp = self.props
  local ground, floor = pp.ground, pp.floor
  if spr == 'sp_player_ribbet' and ground == 'deep' then return spr end
  if (floor == 'floor2' or floor == 'floor3') and not pp.is_inside then return spr .. '_algae' end
  if ground == 'mud' then return spr .. '_mud' end
  if ground == 'water' then return spr .. '_water' end
  return spr
end
HOP.groundPose = groundPose

local function pose(self, spr)
  spr = groundPose(self, spr)
  self.sprite_id = spr
  self.props.reflection_spr = spr
end

-- the player's step: frozen and posed while charging; in the air the frog
-- follows the hop's curve (the game's step runs with walking blocked by
-- `hopping`, then Core places the frog and its pose, as the game's own lily
-- pad hop does)
local function patchPlayer(p)
  local sc = p.scripts
  if not sc or not sc.step or sc.mudcow_hop then return end
  sc.mudcow_hop = true
  local orig = sc.step
  sc.step = function(self, dt, ...)
    local f = HOP.flight
    -- moved by something else (respawn, a teleport): the hop is over
    if f and (math.abs(self.x - f.x) > 1 or math.abs(self.y - f.y) > 1) then
      HOP.flight, f = nil, nil
      self.props.hopping = false
    end
    local aiming = HOP.state and HOP.state.aiming and FROZEN[HOP.state.kind] and HOP.state.kind
    if aiming or f then self.props.hopping = true end   -- no walking
    local r = orig(self, dt, ...)
    -- a charged tongue out: the frog keeps facing it (the game's step turns
    -- the frog the way it walks); once it's back in, it's over
    local s = HOP.shot
    if s and not self.props.nom then
      HOP.shot = nil
    elseif s then
      local side = s.ux < 0 and -1 or 1
      self.scale_x = side
      self.scale_ox = side == 1 and 0 or 16
    end
    if aiming then
      self.props.hopping = true   -- the game frees it on open ground
      pose(self, POSE[aiming])
    elseif f then
      self.props.hopping = true   -- (also hides the game's "stuck" bubble over deep water)
      f.v = math.min(1, f.v + HOP.SPEED * (dt or 0))
      if f.v < 0 then
        pose(self, 'sp_player_crouch')
      else
        local bx, by = f.curve:evaluate(f.v)
        self.x, self.y = bx, by
        self.depth = by + 32
        f.x, f.y = bx, by
        pose(self, 'sp_player_idle')
        if f.v >= 1 then
          HOP.flight = nil
          self.props.hopping = false
        end
      end
    end
    return r
  end
end

-- the game's tongue sprite (8 x 5, drawn from the mouth) while a charged
-- tongue is out, made long (her call, 2026-12-15): its first 4 columns
-- (the base), its middle column (column 5) repeated once per extra pixel,
-- then its last 3 (the tip); mirrored for the left like the game's own
HOP.TONGUE = { base = 4, mid = 4, tip = 3 }   -- base width, middle column (from 0), tip width
-- the pieces of a tongue of length L (>= 8) from bx: { first column, width,
-- x, x scale }
function HOP.tongueParts(bx, side, L)
  local T = HOP.TONGUE
  local n = math.max(1, L - T.base - T.tip)
  local parts = {}
  local x = bx
  parts[1] = { 0, T.base, x, side }
  x = x + side * T.base
  parts[2] = { T.mid, 1, x, side * n }
  x = x + side * n
  parts[3] = { 8 - T.tip, T.tip, x, side }
  return parts
end
local tongue_quads = {}
-- (x, y) is where the game draws its own; sx its facing
function HOP.drawTongue(draw, x, y, sx)
  local s = HOP.shot
  local p = game.g.player
  if not s or not p or not p.props.nom then HOP.shot = nil return false end
  local px = x - ((sx or 1) == 1 and 13 or 4)
  -- from the mouth on the shot's side (even if the frog was turned since),
  -- where the game starts its own
  local side = s.ux < 0 and -1 or 1
  local bx = px + (side == 1 and 13 or 4)
  local L = math.max(8, math.floor(math.abs(px + 8 + side * s.len - bx) + 0.5))
  local spr = tn.internals.sprites and tn.internals.sprites['sp_player_tongue']
  local q = spr and spr.frames and spr.frames[1]
  if not (q and q.getViewport and spr.texture and love.graphics.newQuad) then
    draw('sp_player_tongue', 1, bx, y, 0, side * L / 8, 1)   -- (no quads: stretched)
    return true
  end
  local qx, qy = q:getViewport()
  local tw, th = spr.texture:getDimensions()
  for _, pt in ipairs(HOP.tongueParts(bx, side, L)) do
    local key = pt[1] .. ':' .. pt[2]
    local quad = tongue_quads[key]
    if not quad or tongue_quads.qx ~= qx or tongue_quads.qy ~= qy then
      if tongue_quads.qx ~= qx or tongue_quads.qy ~= qy then tongue_quads = { qx = qx, qy = qy } end
      quad = love.graphics.newQuad(qx + pt[1], qy, pt[2], 5, tw, th)
      tongue_quads[key] = quad
    end
    love.graphics.draw(spr.texture, quad, pt[3], y, 0, pt[4], 1)
  end
  return true
end

function HOP.step()
  local p = game.g.player
  if not p then HOP.state, HOP.flight, HOP.shot = nil, nil, nil return end
  if HOP.shot and not p.props.nom then HOP.shot = nil end   -- the tongue is back in
  patchPlayer(p)
  KEYS.wrapEat()
  local st = HOP.state
  if not st then return end
  local now = love.timer.getTime()
  -- something took over (a menu, the pause menu, a cutscene): nothing
  local g = game.g
  if g.paused or g.cutscene or g.book ~= nil or g.game_state ~= 'GAME' then
    stopAiming(p, st)
    HOP.state = nil
    return
  end
  if down(st) then
    if not st.aiming and now - st.t0 >= HOP.HOLD then
      local c = HOP.cfg(st.kind)
      -- no hunger to pay and disable_if_no_resource: no charging
      if not (st.kind ~= 'hop' and c.disable_if_no_resource and hungry(p, c)) then st.aiming = true end
    end
    if st.aiming and AIMED[st.kind] and FROZEN[st.kind] then
      -- face the aim
      local ux = aimDir(p, st)
      if ux and ux ~= 0 then
        p.scale_x = ux > 0 and 1 or -1
        p.scale_ox = p.scale_x == 1 and 0 or 16
      end
    end
    return
  end
  HOP.state = nil
  release(p, st, now)
end
end -- HOP

----------------------------------------------------------------------------
-- MODMENU: the Modding menu and the mod settings registry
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
do

function MODMENU.registry() return U.shared('settings') end

-- a mod's wrench window rows: items with a tab show in the Settings tabs instead
-- (wrench = true: in both)
function MODMENU.panelItems(entry)
  local out = {}
  for _, it in ipairs(entry.items or {}) do if not it.tab or it.wrench then table.insert(out, it) end end
  return out
end
local last_reg_count = -1

local function regCount()
  local n = 0
  for _ in pairs(MODMENU.registry()) do n = n + 1 end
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

function MODMENU.entryNeedsRestart(entry)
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
  for _, entry in pairs(MODMENU.registry()) do
    if MODMENU.entryNeedsRestart(entry) then return true end
  end
  return false
end

-- orange "!" (the game's own) and the note in the warning colour
function MODMENU.drawRestartNote(x, y)
  local L = game.g.locale
  tn.draw.sprite('sp_book_pingy3', 1, x, y + 1)
  tn.draw.text(L['mudcow_restart_note'] or 'Restart the game to apply mod changes.', x + 10, y,
    game.g.colors.font_temperature or game.g.colors.font_white)
end

function MODMENU.setValue(entry, key, value)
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
  return U.centredX(MOD_PANEL_W), U.baseMenuY() or math.floor((game.g.game_height - (scroll_height + 100)) / 2)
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
    local dx = U.bannerOff(m.rel_x, w) - math.floor((w - U.TITLE_W) / 2)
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
    return U.with(function() tn.draw.sprite, tn.draw.text = spr, txt end, orig, m, mx, my, bg)
  end
end

local function layoutVanillaMenus()
  local c = game.g.controller
  local by = U.baseMenuY()
  if not c or not by then return end
  for name, w in pairs(VANILLA_PANELS) do
    local m = c.props[name]
    if m and m.relative then
      patchMenuTitle(m, w)
      local rx = U.centredX(w)
      if m.rel_x ~= rx or m.rel_y ~= by then m:relative(rx, by) end
      local bx = U.buttonOff(m.rel_x, w)
      if m.back and m.back.reposition and m.back.ox ~= bx then m.back:reposition(bx, m.back.oy) end
    end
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

local function patchModdingMenu()
  local menu = game.g.controller and game.g.controller.props.modding
  if not menu or menu.mudcow_patched then return end
  menu.mudcow_patched = true

  local scroll_height = tn.util.ternary(game.g.steamdeck, 95, 155)
  menu.scroller = love.graphics.newCanvas(MOD_CARD_W, scroll_height)

  menu.scripts.draw = function(m, mx, my, bg)
    if bg then
      local theight = tn.util.ternary(game.g.steamdeck, 110, 155)
      U.drawPanel(m, mx, my, MOD_PANEL_W, theight + 80, game.g.locale['modding_title'], 0, true)
      tn.draw.slice('sp_menu_bg', 3, mx + 5, my + 75, MOD_CARD_W, theight)
      tn.draw.text(game.g.locale['modding_desc'], mx + 9, my + 6, game.g.colors.font_grey, nil, MOD_PANEL_W - 6, 'left')
      if restartNeeded() then MODMENU.drawRestartNote(mx + 9, my + 62) end
    else
      love.graphics.draw(m.scroller, mx + 7, my + 77)
    end
  end

  local orig_refresh = menu.scripts.refresh
  menu.scripts.refresh = function(m, ...)
    local res = orig_refresh(m, ...)
    local reg = MODMENU.registry()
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
      if entry and info.active and info.valid and #MODMENU.panelItems(entry) > 0 then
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
  local bx = U.buttonOff(menu.rel_x, MOD_PANEL_W)
  if menu.back and menu.back.ox ~= bx then menu.back:reposition(bx, menu.back.oy) end
  if moved or regCount() ~= last_reg_count then
    menu:call('refresh')
  end
end

function MODMENU.load()
  snapshotMods()   -- mod ticks as the game started, for the restart note
  patchModdingMenu()
end

function MODMENU.step()
  layoutModdingMenu()
  layoutVanillaMenus()
end

end -- MODMENU

----------------------------------------------------------------------------
-- SHOP: tabs down the left of every vendor, and Craft / Buy / Sell modes.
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
-- Vendors: hopert, ribbert, kroaka, annura, chauna, dumeril, and craftingbench
-- (the Crafting Bench, empty until a mod adds to it). See README.
----------------------------------------------------------------------------
do

local SHOP_NPCS = { npc1 = 'hopert', npc2 = 'ribbert', npc3 = 'kroaka', npc4 = 'annura', npc6 = 'chauna', npc7 = 'dumeril' }
local CRAFTING_BENCH = 'mudcow_craftingbench'   -- the object / item; its shop file is craftingbench.json
-- what Hopert asks for it (Core's sell_craftingbench setting)
local CRAFTING_BENCH_ENTRY = { item = CRAFTING_BENCH, craft = { { 'log', 10 }, { 'crate1', 1 } } }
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

local function shopRegistry() return U.shared('shops') end

local function decode(raw)
  if type(raw) ~= 'string' then return nil end
  local ok, d = pcall(tn.internals.json.decode, raw)
  if ok and type(d) == 'table' then return d end
  return nil
end

function U.copy(v)
  if type(v) ~= 'table' then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = U.copy(x) end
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
    table.insert(t.items, U.copy(entry))
  end
  function api.set(name, item, fields)
    local d = vendor(name)
    if not d or type(fields) ~= 'table' then return end
    each(d, function(t, i, e)
      if e.item ~= item then return end
      for k, v in pairs(fields) do
        if v == false and k ~= 'unlock' then e[k] = nil else e[k] = U.copy(v) end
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
  local files = { [CRAFTING_BENCH] = 'craftingbench' }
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
  -- with the setting on, Hopert sells the Crafting Bench (even before any mod puts
  -- recipes on it; her call, 2026-12-12)
  if core_cfg.sell_craftingbench and byname.hopert then
    local has = false
    for _, t in ipairs(byname.hopert.tabs or {}) do
      for _, e in ipairs(type(t.items) == 'table' and t.items or {}) do
        if type(e) == 'table' and e.item == CRAFTING_BENCH then has = true end
      end
    end
    if not has then api.add('hopert', 'machine', CRAFTING_BENCH_ENTRY) end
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
  if not inst.props.unlocks then return false end   -- the Crafting Bench has no unlocks
  if key == nil then
    local def = game.g.dictionary[e.item]
    key = def and def.progress
  end
  return key ~= nil and not inst.props.unlocks[key]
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

-- the slots a trade uses, as the game's trade sees them: open menus that
-- belong to something (not the player's own on a Steam Deck), frogs counted as
-- their species, never pets. fn(slot, item)
function U.eachTradeSlot(fn)
  tn.util.withMenus(function(menu)
    if not menu.inst or not menu.slots then return end
    if game.g.steamdeck and menu == game.g.player.menu then return end
    for _, slot in ipairs(menu.slots) do
      local item = slot.props.item
      if item == 'frog' then item = slot.props.stats.species end
      if item ~= nil and item ~= '' and slot.props.pet == false then fn(slot, item) end
    end
  end)
end

-- take the ingredients from the open menus, like the game's trade does, but
-- tools (stored with a count of 0) are taken too
local function takeItems(item, needed)
  U.eachTradeSlot(function(slot, sitem)
    if sitem ~= item or needed <= 0 then return end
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
  if inst.oid ~= CRAFTING_BENCH then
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
  spr = U.iconSprite(spr)
  if spr then tn.draw.sprite(spr, 1, x + 1, y + 1) end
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
  -- Trade is the shop's Proceed button and stays on a gamepad (the game hid
  -- it and drew "(X) TRADE" in its place: its draw runs as on a keyboard)
  KEYS.markPrompt(m.props.trade, 'proceed')
  if inst.scripts.checkCrafting then
    local check = inst.scripts.checkCrafting
    inst.scripts.checkCrafting = function(self, ...)
      local res = check(self, ...)
      m.props.trade.visible = true
      return res
    end
  end
  local orig_draw = m.scripts.draw
  m.scripts.draw = function(menu, mx, my, bg)
    if shop_data[inst.oid] and bg == true then
      tn.draw.slice('sp_npc_bg', 1, mx + 6, my + 16, SHOP_SHIFT - 6, 135)
    end
    local pad = game.g.gamepad
    game.g.gamepad = false
    return U.with(function() game.g.gamepad = pad end, orig_draw, menu, mx + SHOP_SHIFT, my, bg)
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
    if shop_data[self.oid] or self.oid == CRAFTING_BENCH then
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
      if shop_data[inst.oid] or inst.oid == CRAFTING_BENCH then return shopSlotDraw(self, x, y) end
      if od then return od(self, x, y) end
      return self:drawself()
    end
    ui.scripts.click = function(self, ...)
      if shop_data[inst.oid] or inst.oid == CRAFTING_BENCH then return shopSlotClick(self) end
      if oc then return oc(self, ...) end
    end
  end
  local orig_trade = m.props.trade.scripts.click
  m.props.trade.scripts.click = function(self, ...)
    if shop_data[inst.oid] or inst.oid == CRAFTING_BENCH then return shopTrade(self) end
    if orig_trade then return orig_trade(self, ...) end
  end
  inst:call('stock')
end

local function patchShops()
  for oid in pairs(SHOP_NPCS) do patchShop(game.g[oid]) end
end

----------------------------------------------------------------------------
-- Crafting Bench: a placeable machine whose menu is a shop with no vendor,
-- stocked from craftingbench.json. Placed ones are kept in mods/data (not the
-- game save, which loads before mods and would not know the Crafting Bench).
----------------------------------------------------------------------------

local crafting_benches = {}   -- the Crafting Bench objects in the world
local fresh_world = false     -- a brand new world in this slot starts with none

local function craftingBenchDraw(menu, mx, my, bg)
  if bg ~= true then return end
  tn.draw.slice('sp_npc_bg', 1, mx + 6, my + 16, 113, 135)
  -- the Crafting Bench itself where a vendor would stand
  tn.draw.sprite('sp_' .. CRAFTING_BENCH, 1, mx + 38, my + 18, 0, 3, 3)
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
local function craftingBenchChange(self)
  local have = {}
  U.eachTradeSlot(function(sl, item) have[item] = (have[item] or 0) + math.max(sl.props.count, 1) end)
  local p = self.menu.props
  local ok = 0
  for _, r in ipairs(p.recipes) do
    r.props.have = math.min(have[r.props.item] or 0, 99)
    r.props.valid = r.props.have >= r.props.count
    if r.props.valid then ok = ok + 1 end
  end
  p.trade.props.valid = ok >= #p.recipes and p.output.props.item ~= ''
end

local function defineCraftingBench(id)
  tn.class.texture:new('mudcow_craftingbench_tex', id .. '/mudcow_craftingbench.png')
  tn.class.sprite:new('sp_' .. CRAFTING_BENCH, 'mudcow_craftingbench_tex', 0, 0, 16, 16, 1)
  tn.class.sprite:new('sp_' .. CRAFTING_BENCH .. '_item', 'mudcow_craftingbench_tex', 16, 0, 16, 16, 2)
  game.g.dictionary[CRAFTING_BENCH] = {
    oid = CRAFTING_BENCH, category = 'furniture', tools = { 'mouse', 'hammer' }, hp = { 2, 2 }, depth = -2,
    placeable = CRAFTING_BENCH, ground = { 'grass', 'floor', 'inside', 'water', 'mud' },
    menu = { w = 198, h = 161, type = 'sp_menu3', slots = {}, help = {} },
  }
  game.class[CRAFTING_BENCH] = {
    new = function(self, x, y, def, layer)
      local obj = game.class.mobj:new(x, y, def or game.g.dictionary[CRAFTING_BENCH], layer)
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
      m.scripts.draw = craftingBenchDraw
      table.insert(crafting_benches, obj)
      patchShop(obj)
      return obj
    end,
    change = craftingBenchChange,
    -- never in the game's own save (see above)
    save = function() return nil end,
  }
  game.g.locale[CRAFTING_BENCH .. '_name'] = 'Crafting Bench'
  game.g.locale[CRAFTING_BENCH .. '_tooltip'] = 'Place it, then craft things from materials.'
end

-- the placed Crafting Benches of this save slot
local function craftingBenchFile()
  return 'mudcow_craftingbenches_slot' .. tostring((game.g.settings and game.g.settings.file) or '1') .. '.json'
end

local function saveCraftingBenches()
  local list = {}
  for _, b in ipairs(crafting_benches) do
    if not b.destroyed then
      table.insert(list, { x = b.x, y = b.y, l = b.layer, a = b.props.awake_only == true, d = b.props.dream_only == true,
        room = b.props.room and b.props.room.props and b.props.room.props.rid or nil })
    end
  end
  mod.save({ crafting_benches = list }, craftingBenchFile())
end

local function restoreCraftingBenches()
  for _, b in ipairs(crafting_benches) do
    if not b.destroyed then pcall(function() b:destroy() end) end
  end
  crafting_benches = {}
  if fresh_world then
    fresh_world = false
    mod.save({ crafting_benches = {} }, craftingBenchFile())
    return
  end
  local data = mod.load(craftingBenchFile())
  local list = type(data) == 'table' and data.crafting_benches
  if type(list) ~= 'table' then return end
  for _, p in ipairs(list) do
    local inst = game.class[CRAFTING_BENCH]:new(p.x, p.y, game.g.dictionary[CRAFTING_BENCH], p.l)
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

-- reread the files, rerun every mod's changes and refresh every vendor and Crafting Bench
function SHOP.reload()
  loadShops()
  shop_state = {}
  for oid in pairs(SHOP_NPCS) do
    local inst = game.g[oid]
    if inst and inst.menu and inst.menu.mb_shop then inst:call('stock') end
  end
  for _, b in ipairs(crafting_benches) do
    if not b.destroyed then b:call('stock') end
  end
end


function SHOP.load(id)
  core_id = id
  defineCraftingBench(id)
  -- the mode icons: row 5 of mudcow_icons.png (U.loadSprites)
  for mode, x in pairs(MODE_SPRITE_X) do
    tn.class.sprite:new(MODE_ICON[mode], 'mudcow_icons', x, 4 * 16, 16, 16, 1)
  end
  -- a brand new world in a slot starts with no Crafting Benches
  local orig_reset = game.world.resetGame
  if orig_reset then
    game.world.resetGame = function(clear, ...)
      if clear == true then fresh_world = true end
      return orig_reset(clear, ...)
    end
  end
  loadShops()
  patchShops()
end

function SHOP.step()
  -- a mod that loaded after Core registers its shop changes late
  local n = 0
  for _, fn in pairs(shopRegistry()) do if type(fn) == 'function' then n = n + 1 end end
  if n ~= shop_reg_count then SHOP.reload() end
  patchShops()          -- vendors are made again when a save loads
end

SHOP.start = restoreCraftingBenches
SHOP.save = saveCraftingBenches

end -- SHOP

----------------------------------------------------------------------------
-- INV: player inventory. Slot 1 is the empty hand, 2-10 the hotbar, 11-30 the
-- inventory rows (hidden until opened)
----------------------------------------------------------------------------
do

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
  slot:call('set', item, src.props.count, U.copy(src.props.stats or {}))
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

INV.load = patchAddSlot
INV.step = patchHotbar   -- the player (and its slots) is made again when a save loads

end -- INV

----------------------------------------------------------------------------
-- PAUSE: Escape in game opens a copy of the title menu without its logo
-- (Resume, Settings, Achievements, Modding, Save & Quit) instead of Settings. Settings,
-- Achievements and Modding open as on the title screen, and their Back (or
-- Escape) comes back here.
----------------------------------------------------------------------------
do

local function hudOpen()
  local p = game.g.player
  if not p then return end
  p.menu:open()
  if p.props.open then p.utility:open() end
  p.library:open()
  p.gui_tl:open()
  p.gui_tr:open()
end

function PAUSE.open()
  if not PAUSE.menu then return end
  PAUSE.menu:open()
  U.padFocus(PAUSE.menu, PAUSE.menu.resume)
end

function PAUSE.resume()
  if PAUSE.menu then PAUSE.menu:close() end
  game.g.paused = false
  hudOpen()
  game.g.highlighted_menu = nil
  game.g.highlighted_ui = nil
end

-- the system menus that can be open while paused in game
local SYSTEM_MENUS = { 'settings', 'a11y', 'controls', 'achievements', 'modding' }
local function anyPauseMenuOpen()
  if PAUSE.menu and PAUSE.menu.is_open then return true end
  if SET.isOpen and SET.isOpen() then return true end
  local c = game.g.controller and game.g.controller.props
  for _, name in ipairs(SYSTEM_MENUS) do
    if c and c[name] and c[name].is_open then return true end
  end
  return false
end

-- close every menu opened from the pause menu, and resume
function PAUSE.closeAll()
  if SET.close then SET.close() end
  local c = game.g.controller and game.g.controller.props
  for _, name in ipairs(SYSTEM_MENUS) do
    if c and c[name] and c[name].is_open then c[name]:close() end
  end
  PAUSE.resume()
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
    PAUSE.open()
  end
end

local function makePauseMenu()
  local c = game.g.controller
  -- createButton lives on the controller class (extend copies it into scripts)
  local cls = game.class.controller
  if PAUSE.menu or not c or not (cls and cls.createButton) or not (tn.class.menu and tn.class.menu.new) then return end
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
    KEYS.adoptButton(b, 'slate')
    b.scripts.click = function()
      game.g.audio:call('play', 'click')
      fn()
    end
    return b
  end
  m.resume = button(0, 'mudcow_menu_resume', PAUSE.resume)
  button(21, 'ui_menu_settings', function()
    m:close()
    c.props.settings.back.props.label = 'ui_menu_back'
    c.props.settings:open()
    U.padFocus(c.props.settings, c.props.settings.back)
  end)
  button(42, 'achievements_title', function()
    m:close()
    c.props.achievements:open()
    U.padFocus(c.props.achievements, c.props.achievements.back)
  end)
  button(63, 'modding_title', function()
    m:close()
    c.props.modding:open()
    if game.modding and game.modding.getMods then game.modding.getMods() end
    U.padFocus(c.props.modding, c.props.modding.back)
  end)
  button(84, 'ui_menu_savequit', function()
    if not game.g.game_saving then
      game.g.game_savequit = true
      game.world.saveGame(game.g.settings.file)
    end
  end)
  PAUSE.menu = m
  for _, name in ipairs({ 'settings', 'achievements', 'modding' }) do backToPause(c.props[name]) end
end

-- while paused the world under the menus can't be pointed at: no object or
-- floor highlight, no "too far away" or placement hints
function PAUSE.worldBlocked()
  return game.g.game_state == 'GAME' and game.g.paused == true
end

local function patchTooltip()
  local orig = game.ui and game.ui.getTooltip
  if not orig or game.ui.mudcow_paused_tooltip then return end
  game.ui.mudcow_paused_tooltip = true
  game.ui.getTooltip = function(...)
    if PAUSE.worldBlocked() then
      tn.highlighted.obj = nil
      game.g.highlighted_obj = nil
      game.g.highlighted_floor = nil
      game.g.highlighted_ice = nil
      -- the game's own checks skip the world when a menu is highlighted
      if not game.g.highlighted_menu then game.g.highlighted_menu = PAUSE.menu end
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
    -- keyboard: the game expands while SHIFT is held: Expand Tooltips' keys
    KEYS.in_tooltip = true
    local ui = game.g.highlighted_ui
    if ui and ui.type == 'slot' and ui.props and ui.props.item and ui.props.item ~= '' then
      local def = game.g.dictionary[ui.props.item]
      if def and def.tooltip_oid then def = game.g.dictionary[def.tooltip_oid] end
      if def and def.category == nil then
        def.category = 'mudcow_unknown'   -- its name: U.LOCALE
      end
    end
    -- Auto Target (keyboard): its pick first; no "can't be reached" then
    local loc = game.g.locale
    local too_far = loc and loc.error_too_far
    if not PAUSE.worldBlocked() and KEYS.ia.pick() and too_far then loc.error_too_far = '' end
    return U.with(function()
      game.g.joystick = real
      KEYS.in_tooltip = nil
      if a11y then a11y.expand_tooltips = was_expand end
      if loc and too_far then loc.error_too_far = too_far end
    end, orig, ...)
  end
end

local function stepPause()
  -- the game reloads its locale on a language change
  makePauseMenu()
  if not PAUSE.menu then return end
  -- left the game (Save & Quit) or unpaused some other way (gamepad)
  if PAUSE.menu.is_open and (game.g.game_state ~= 'GAME' or not game.g.paused) then PAUSE.menu:close() end
  -- safety net: paused in game with no menu open (nothing could unpause it)
  if game.g.game_state == 'GAME' and game.g.paused and not game.g.game_savequit and not anyPauseMenuOpen() then
    PAUSE.resume()
  end
  local rx, ry = pausePos()
  if PAUSE.menu.rel_x ~= rx or PAUSE.menu.rel_y ~= ry then PAUSE.menu:relative(rx, ry) end
end

function PAUSE.load()
  -- Escape in game opens the pause menu instead of Settings
  local orig_pause = game.world.pauseGame
  if orig_pause then
    game.world.pauseGame = function(...)
      local res = orig_pause(...)
      makePauseMenu()
      if PAUSE.menu then
        game.g.controller.props.settings:close()
        PAUSE.open()
      end
      return res
    end
  end
  patchTooltip()
end

PAUSE.step = stepPause

end -- PAUSE

----------------------------------------------------------------------------
-- SET: tabbed Settings. Replaces the game's Settings and Accessibility windows with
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
do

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
  local KEY_W = 53                       -- sp_button_controls_l (choice buttons)
  local SLOT_W = 45                      -- a bind slot: her large keycap's box
  local BIND_LIFT = 1                    -- bind slots sit 2 px higher than the other rows' controls (her call, 2026-12-15): y + 1 + mid - 2
  local SLOT_S = 22                      -- one of a row of four bind slots (Books)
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
    mudcow_photo_label = 'Photo Mode', mudcow_qstack_label = 'Quickstack', mudcow_proceed_label = 'Proceed', mudcow_back_label = 'Back', mudcow_interact_label = 'Interact',
    mudcow_ctrl_menu = 'Menu', mudcow_ctrl_gameplay = 'Gameplay', mudcow_ctrl_interface = 'Interface',
  }

  for k, v in pairs(SET_TEXT) do U.LOCALE[k] = v end
  for k, v in pairs(SET_TIPS) do U.LOCALE[k] = v end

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
    -- every action's binds, from the action table (ACT): keyboard / mouse, gamepad
    { id = 'controls', title = 'mudcow_set_controls', icon = 'sp_mudcow_settab_controls', bind = 'key' },
    { id = 'gamepad', title = 'mudcow_set_gamepad', icon = 'sp_mudcow_settab_gamepad', bind = 'pad' },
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
  local set_mod = nil          -- { entry, title } while showing one mod's settings (its wrench)

  -- a mod's own settings have no tab column
  local function tabw() return set_mod and 0 or TABW end

  local function tabRegistry() return U.shared('settings_tabs') end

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

  -- other mods' rows for a tab, from the settings registry (items with tab =)
  local function modRows(tab_id)
    local rows, ids = {}, {}
    for id in pairs(MODMENU.registry()) do table.insert(ids, id) end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local entry = MODMENU.registry()[id]
      for _, it in ipairs(entry.items or {}) do
        if it.tab == tab_id then table.insert(rows, { kind = 'mod', entry = entry, item = it, label = it.label, tip = it.tip }) end
      end
    end
    return rows
  end

  -- the Keybinds and Gamepad tabs (her layout, 2026-12-14): a row per action
  -- of the action table (ACT), a subtab per group, in a list that scrolls
  -- inside the standard panel (wheel / right stick; the d-pad scrolls with
  -- the highlight). Locked actions are shown on a dimmed slot
  local BIND_SUBTABS = {
    { id = 'menu', title = 'Menu', icon = 'sp_mudcow_ctrltab_general' },
    { id = 'gameplay', title = 'Gameplay', icon = 'sp_mudcow_ctrltab_gameplay' },
    { id = 'interface', title = 'Interface', icon = 'sp_mudcow_ctrltab_inventory' },
  }
  local BIND_TOP = 30              -- the list's top (under the subtab buttons)
  local BIND_BOTTOM = STD_H - 4    -- and its bottom
  local BIND_ROW = 18
  local bind_sub = 'menu'
  local bind_first = 1             -- the first row shown (the list's scroll)
  local bind_max = 1               -- the last row that can be first
  local bind_total, bind_shown = 0, 0
  local function pickBindSubtab(id)
    PAD.wait = nil
    CTRL.cancelRebind()
    bind_sub = id
    bind_first = 1
    set_sig = nil   -- rebuild
  end
  -- locked actions: what their dimmed slot shows ('*mouse' = the mouse; '-'
  -- a dash); Movement and the hotbar slots are one row each
  local LOCKED_ROW = {
    up = { label = 'Movement', tip = 'Walk. Always W A S D, or the left stick.', key = { 'w', 'a', 's', 'd' }, pad = { 'lstick' } },
    slot1 = { label = 'Hotbar Slots', tip = 'Selects a hotbar slot. Always 1 to 9 and 0.', key = { '1', '-', '0' }, pad = {} },
    aim = { key = { '*mouse' }, pad = { 'rstick' } },
  }
  local SKIP = { down = true, left = true, right = true }
  for i = 2, 10 do SKIP['slot' .. i] = true end
  local function bindRows(kind)
    local rows = {}
    -- the Gamepad tab's own settings first (Swap Gamepad Sticks, Book Navigation)
    if kind == 'pad' and bind_sub == 'menu' then
      for _, r in ipairs(modRows('gamepad')) do table.insert(rows, r) end
    end
    for _, t in ipairs(ACT.LIST) do
      if t.sub == bind_sub and not SKIP[t.id] then
        local label = t.label .. (t.hold and ' (Hold)' or '')
        if t.locked then
          local lr = LOCKED_ROW[t.id] or {}
          local tokens = lr[kind]
          if not tokens then tokens = { kind == 'key' and (ACT.keys(t.id)) or ACT.pad(t.id) } end
          table.insert(rows, { kind = 'bindlocked', bind = kind, label = lr.label or label, tip = lr.tip or t.tip, tokens = tokens })
        else
          table.insert(rows, { kind = 'bind', bind = kind, act = t, label = label, tip = t.tip })
        end
      end
    end
    return rows
  end

  local function tabRows(tab)
    if tab.bind then return bindRows(tab.bind) end
    local rows = {}
    for _, r in ipairs(tab.rows or {}) do
      if not (r.pad_hidden and padOnly()) then table.insert(rows, r) end
    end
    for _, r in ipairs(modRows(tab.id)) do table.insert(rows, r) end
    return rows
  end

  -- what the tab column and rows are made from (checked every step: a
  -- change means a rebuild)
  local function regSignature()
    local parts = {}
    local tabs = allTabs()
    for _, t in ipairs(tabs) do table.insert(parts, t.id) end
    local rows = {}   -- mod rows per tab, in one pass over the registry
    for _, entry in pairs(MODMENU.registry()) do
      for _, it in ipairs(entry.items or {}) do
        if it.tab then rows[it.tab] = (rows[it.tab] or 0) + 1 end
      end
    end
    for _, t in ipairs(tabs) do table.insert(parts, tostring(rows[t.id] or 0)) end
    table.insert(parts, tostring(padOnly()))
    table.insert(parts, bind_sub)
    if set_mod then table.insert(parts, 'mod' .. #MODMENU.panelItems(set_mod.entry)) end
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
      MODMENU.setValue(r.entry, r.item.key, v)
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

  local openSettings, leaveSettings   -- below

  -- tab buttons down the left of a window (ours or the Controls window)
  local function addTabs(menu, list)
    for i, t in ipairs(allTabs()) do
      local ui = game.class.ui_button:new(TAB_X, TAB_Y + (i - 1) * TAB_STEP, 'sp_mudcow_maintab', menu, 'mudcow_set_tab')
      ui.scripts.draw = function(self, x, y)
        local cur = (set_menu and set_menu.is_open) and set_tab or 'controls'
        U.drawTabSlot('sp_mudcow_maintab', U.tabFrame(cur == t.id, self), t.icon, x, y)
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

  -- a bind slot's button: click waits for a key / button, middle click puts
  -- back the default, right click unbinds (her call; gamepad: Start unbinds)
  local function bindSlot(m, r, i, x, y)
    local t, pad = r.act, r.bind == 'pad'
    local b = game.class.ui_button:new(x, y, 'sp_button_controls_l', m, 'mudcow_set_btn')
    widen(b, SLOT_W)
    if pad then b.mudcow_pad_job = t.id else b.mudcow_key_slot = { t.id, i } end
    b.scripts.click = function(self, mbtn)
      game.g.audio:call('play', 'click')
      local right, middle = mbtn == 2 or mbtn == 'right', mbtn == 3 or mbtn == 'middle'
      CTRL.cancelRebind()
      PAD.wait = nil
      if pad then
        if middle then ACT.setPad(t.id, nil) elseif right then ACT.setPad(t.id, '') else PAD.wait = t.id end
      else
        if middle then ACT.setKey(t.id, i, nil) elseif right then ACT.setKey(t.id, i, '') else KEYS.waitKey(t.id, i) end
      end
    end
    b.scripts.draw = function(self, bx, by)
      local token, state
      if pad then
        token, state = ACT.pad(t.id), (PAD.wait == t.id) and 'wait' or nil
      else
        token, state = select(i, ACT.keys(t.id)), KEYS.keyState(t.id, i)
      end
      GLYPH.slot(r.bind, token, bx + SLOT_W, by, { state = state, hover = tn.highlighted.ui == self.id, w = SLOT_W })
    end
    return b
  end

  -- make one laid-out row's UI (e: { row, y, h, cw, base })
  local function makeRow(m, e)
    local r, y, rh, cw = e.row, e.y, e.h, e.cw
    local mtype = r.kind == 'mod' and r.item.type or nil
    local opts = (mtype == 'choice') and (r.item.options or {}) or nil
    if r.kind == 'header' then return end
    if r.kind == 'language' then
      for l, lang in ipairs(game.g.language_list or {}) do
        table.insert(set_ui, game.class.ui_language:new(4 + (l - 1) * 18, y, m, lang))
      end
      return
    end
    local mid = math.floor((rh - e.base) / 2)
    local by = y + 2 + mid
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
      widen(k, cw)
      k.scripts.draw = function(self, x, yy)
        GLYPH.slot('key', rowValue(r), x + cw, yy,
          { state = (set_key_wait == r) and 'wait' or nil, hover = tn.highlighted.ui == self.id, w = cw })
      end
    elseif r.kind == 'bind' then
      -- keyboard: two slots (the action's two binds); gamepad: one
      for i = 1, (r.bind == 'key') and 2 or 1 do
        table.insert(set_ui, bindSlot(m, r, i, CTRL_R - cw + (i - 1) * (SLOT_W + 2), y + mid - BIND_LIFT))
      end
    elseif r.kind == 'bindlocked' then
      -- shown, not rebindable: the dimmed slot is drawn with the panel
    else   -- toggles: window, a11y, mod toggle
      local on = button(m, set_ui, SET_A_X, by, 'sp_button_check_tick', function() setRow(r, true) end)
      local off = button(m, set_ui, SET_B_X, by, 'sp_button_check_cross', function() setRow(r, false) end)
      on.mudcow_on = function() return rowValue(r) == true end
      off.mudcow_on = function() return rowValue(r) ~= true end
    end
  end

  -- lay out and make the current tab's rows
  local function buildSettings()
    local m = set_menu
    destroyAll(set_ui)
    set_rows = {}
    local rows
    local tab = not set_mod and (tabById(set_tab) or SET_TABS[1]) or nil
    if set_mod then
      rows = {}
      for _, it in ipairs(MODMENU.panelItems(set_mod.entry)) do
        table.insert(rows, { kind = 'mod', entry = set_mod.entry, item = it, label = it.label, tip = it.tip })
      end
    else
      addTabs(m, set_ui)
      rows = tabRows(tab)
    end
    local bind_tab = tab and tab.bind
    if bind_tab then
      U.subtabs(m, BIND_SUBTABS, 'mudcow_set_btn', function(id) return bind_sub == id end, pickBindSubtab, set_ui)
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
    -- measure every row: its control's width, the room for its label, its height
    local laid = {}
    local y = bind_tab and BIND_TOP or 5
    for i, r in ipairs(rows) do
      local mtype = r.kind == 'mod' and r.item.type or nil
      local cw = 0
      local opts = (mtype == 'choice') and (r.item.options or {}) or nil
      if r.kind == 'bind' or r.kind == 'bindlocked' then
        cw = (r.bind == 'key') and (SLOT_W * 2 + 2) or SLOT_W
      elseif r.kind == 'number' or mtype == 'number' then
        cw = ARROW_W * 2 + VALUE_W
      elseif mtype == 'key' then
        cw = SLOT_W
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
      local base = (r.kind == 'bind' or r.kind == 'bindlocked') and BIND_ROW or SET_ROW
      local rh = base + math.floor((lines - 1) * lh + 0.5)
      local adv = (r.kind == 'header' and SET_HEAD) or (r.kind == 'language' and SET_ROW) or rh
      table.insert(laid, { row = r, y = y, h = rh, adv = adv, lw = lw, cw = cw, base = base, idx = i })
      y = y + adv
    end
    -- a bind tab's list scrolls: only the rows that fit are made
    local off = 0
    if bind_tab then
      local bottom = (#laid > 0) and (laid[#laid].y + laid[#laid].adv) or BIND_TOP
      bind_max = 1
      for i, e in ipairs(laid) do
        if e.y >= bottom - BIND_BOTTOM + BIND_TOP then bind_max = i break end
      end
      bind_first = math.max(1, math.min(bind_first, bind_max))
      off = laid[bind_first] and (laid[bind_first].y - BIND_TOP) or 0
      bind_total, bind_shown = #laid, 0
    end
    for _, e in ipairs(laid) do
      e.y = e.y - off
      if not bind_tab or (e.y >= BIND_TOP and e.y + e.adv <= BIND_BOTTOM) then
        local n0 = #set_ui
        makeRow(m, e)
        for k = n0 + 1, #set_ui do set_ui[k].mudcow_row = e.idx end
        table.insert(set_rows, e)
        if bind_tab then bind_shown = bind_shown + 1 end
      end
    end
    set_h = bind_tab and STD_H or math.max(STD_H, y + 2)   -- one size for every tab
    -- the bind tabs: Reset Mappings above Back
    local back_y = set_h + 7
    if bind_tab then
      local reset = game.class.controller.createButton(game.class.controller, U.buttonOff(m.rel_x, SET_W), set_h + 7, m,
        { label = 'mudcow_pad_reset', type = 'mudcow_set_reset' })
      reset.scripts.click = function()
        game.g.audio:call('play', 'click')
        PAD.wait = nil
        CTRL.cancelRebind()
        if bind_tab == 'pad' then ACT.resetPads() else KEYS.resetKeys() end
      end
      KEYS.adoptButton(reset, 'slate')
      m.pad_reset = reset
      table.insert(set_ui, reset)
      back_y = set_h + 28
    else
      m.pad_reset = nil
    end
    -- Back under the panel, on Settings' own button x
    local back = game.class.controller.createButton(game.class.controller, U.buttonOff(m.rel_x, SET_W), back_y, m,
      { label = 'ui_menu_back', type = 'mudcow_set_back' })
    back.scripts.click = function()
      game.g.audio:call('play', 'click')
      leaveSettings()
    end
    KEYS.markPrompt(back, 'back')
    m.back = back
    table.insert(set_ui, back)
    set_sig = regSignature()
  end

  -- scroll a bind tab's list by step rows (true if it moved)
  local function scrollBy(step)
    local n = math.max(1, math.min(bind_first + step, bind_max))
    if n == bind_first then return false end
    bind_first = n
    buildSettings()
    return true
  end
  local function bindTabOpen()
    if not (set_menu and set_menu.is_open) or set_mod then return false end
    return (tabById(set_tab) or {}).bind ~= nil
  end
  -- the wheel (the game fakes it from the right stick too) over Core's
  -- Settings window scrolls a bind tab's list; it never reaches the game there
  SET.wheel = function(py)
    if not (set_menu and set_menu.is_open) then return false end
    if bindTabOpen() and py and py ~= 0 then scrollBy(py > 0 and -1 or 1) end
    return true
  end
  -- the d-pad from a row of a bind tab: the next row up / down with something
  -- to press, scrolled into view; the button nearest the one it came from
  local function shownRow(row)
    for _, e in ipairs(set_rows) do if e.idx == row then return true end end
    return false
  end
  local function rowStep(cur, step)
    if not bindTabOpen() or not cur.mudcow_row then return nil end
    local cx, row = cur.ox or 0, cur.mudcow_row + step
    while row >= 1 and row <= bind_total do
      while not shownRow(row) and scrollBy(row < bind_first and -1 or 1) do end
      local best, bd
      for _, u in ipairs(set_ui) do
        if u.mudcow_row == row and u.visible ~= false and not u.destroyed then
          local d = math.abs((u.ox or 0) - cx)
          if not best or d < bd then best, bd = u, d end
        end
      end
      if best then return best end
      row = row + step
    end
    return nil
  end

  -- tick / cross and scroll buttons show the current value (frame 3 = chosen)
  local function syncFrames()
    for _, u in ipairs(set_ui) do
      if u.mudcow_on then u.sprite_frame = u.mudcow_on() and 3 or 1 end
    end
  end

  local function drawSettings(menu, mx, my, bg)
    if bg ~= true then return end
    local banner
    if set_mod then
      banner = set_mod.title
    else
      local t = tabById(set_tab) or SET_TABS[1]
      banner = (t.custom and t.title or L(t.title, SET_TEXT[t.title])) .. ' ' .. L('ui_menu_settings', 'Settings')
    end
    U.drawPanel(menu, mx, my, SET_W, set_h, banner, tabw())
    if not set_mod and (tabById(set_tab) or {}).bind then
      tn.draw.sprite('sp_settings_divider', 1, mx + 5, my + 26, 0, SET_W - 10, 1)
    end
    if set_mod and MODMENU.entryNeedsRestart(set_mod.entry) then MODMENU.drawRestartNote(mx + 8, my + set_h - 16) end
    local grey, white = game.g.colors.font_lbgrey, game.g.colors.font_white
    -- a bind tab's scroll bar, down the right edge of the list
    if bindTabOpen() and bind_max > 1 and love.graphics.rectangle and tn.draw.color then
      local top, h = my + BIND_TOP - 2, BIND_BOTTOM - BIND_TOP + 2
      local th = math.max(8, math.floor(h * bind_shown / math.max(1, bind_total)))
      local ty = top + math.floor((h - th) * (bind_first - 1) / (bind_max - 1))
      tn.draw.color(0x84, 0xaa, 0xb8, 0.25)
      love.graphics.rectangle('fill', mx + SET_W - 2, top, 2, h)
      tn.draw.color(0x84, 0xaa, 0xb8, 1)
      love.graphics.rectangle('fill', mx + SET_W - 2, ty, 2, th)
      tn.draw.color(255, 255, 255, 1)
    end
    for i, e in ipairs(set_rows) do
      local r, ry = e.row, my + e.y
      if r.kind == 'header' then
        tn.draw.text(L(r.label, SET_TEXT[r.label]), mx + 8, ry, white)
        if r.right then tn.draw.text(L(r.right, ''), mx, ry, grey, nil, SET_W - 6, 'right') end
        tn.draw.sprite('sp_settings_divider', 1, mx + 5, ry + 12, 0, SET_W - 10, 1)
      elseif r.kind ~= 'language' then
        tn.draw.text(L(r.label, r.label), mx + 8, ry + 2, grey, nil, e.lw, 'left')
        if r.kind == 'bindlocked' then
          -- its binds centred across the option, no slot behind them (her call, 2026-12-16)
          local sx, sy = mx + CTRL_R - e.cw, ry + math.floor((e.h - e.base) / 2) - BIND_LIFT
          local function itemW(tok)
            if tok == '-' then local f = tn.internals.font_char_active return (f and f.getWidth) and f:getWidth('-') or 6 end
            if tok == '*mouse' then return GLYPH.ART['sp_mudcow_mouse_plain'][3] + 2 end
            return (GLYPH.box(r.bind, tok))
          end
          local tw = 0
          for k, tok in ipairs(r.tokens) do tw = tw + itemW(tok) + (k > 1 and 1 or 0) end
          local gx = sx + math.floor((e.cw - tw) / 2)
          for _, tok in ipairs(r.tokens) do
            if tok == '-' then tn.draw.text('-', gx, sy + 2, grey)
            elseif tok == '*mouse' then GLYPH.sprite('sp_mudcow_mouse_plain', gx + 1, sy + 1)
            else GLYPH.draw(r.bind, tok, gx, sy) end
            gx = gx + itemW(tok) + 1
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
    local by = U.baseMenuY()
    if not set_menu or not by then return end
    local rx = U.centredX(SET_W + tabw()) + tabw()
    if set_menu.rel_x ~= rx or set_menu.rel_y ~= by then set_menu:relative(rx, by) end
    if set_menu.back then
      local bx = U.buttonOff(set_menu.rel_x, SET_W)
      if set_menu.back.ox ~= bx then set_menu.back:reposition(bx, set_menu.back.oy) end
    end
  end

  openSettings = function(tab_id)
    makeSettingsMenu()
    if not set_menu then return end
    local c = game.g.controller.props
    set_key_wait = nil
    set_mod = nil
    CTRL.cancelRebind()
    if c.controls and c.controls.is_open then c.controls:close() end
    if tab_id and tab_id ~= set_tab then bind_first = 1 end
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

  -- close Core's Settings window (and the Keybinds window) without going anywhere
  SET.close = function()
    set_key_wait, set_mod = nil, nil
    PAD.wait = nil
    CTRL.cancelRebind()
    if set_menu and set_menu.is_open then set_menu:close() end
  end
  SET.isOpen = function() return set_menu ~= nil and set_menu.is_open end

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
    CTRL.cancelRebind()
    if set_menu then set_menu:close() end
    if game.g.game_state == 'GAME' then
      PAUSE.open()
    else
      c.home:open()
      U.padFocus(c.home, c.home.start)
    end
  end

  -- Escape on any tab leaves Settings (not while a key is being bound)
  -- a key while a row of the window waits for one: Escape cancels waiting
  -- for a gamepad button (Gamepad tab); a mod's key row takes the key
  -- (Delete / Backspace clear it, Escape cancels)
  SET.keyWait = function(k)
    if PAD.wait and k == 'escape' then
      PAD.wait = nil
      return true
    end
    if set_key_wait then
      local r = set_key_wait
      set_key_wait = nil
      if k == 'delete' or k == 'backspace' then MODMENU.setValue(r.entry, r.item.key, '')
      elseif k ~= 'escape' then MODMENU.setValue(r.entry, r.item.key, k) end
      return true
    end
    return false
  end
  -- the Back button of the open Settings window (a tab or a mod's settings)
  SET.backButton = function()
    if set_menu and set_menu.is_open then return set_menu.back end
    return nil
  end

  -- the game draws tooltips on the title screen only while its own
  -- Accessibility or Achievements window is open; draw them for ours
  M.drawSettingsTooltip = function()
    local c = game.g.controller and game.g.controller.props
    if game.g.game_state ~= 'HOME' or not c or not game.g.tooltip or not game.g.tooltip.visible then return end
    if not (set_menu and set_menu.is_open) then return end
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
    if PAUSE.menu and PAUSE.menu.is_open then return PAUSE.menu, 'pause' end
    -- New Game (2026-12-17): the highlight kept on its name box / Wake Up /
    -- Back (something moved it onto the colour buttons with the mouse there,
    -- and the d-pad stopped); the colours stay on the triggers (the game's)
    local c = game.g.game_state == 'HOME' and game.g.controller and game.g.controller.props
    if c and c.new and c.new.is_open then return c.new, 'new' end
  end
  local function newTarget(menu, u)
    return u ~= nil and u.visible ~= false and (u == menu.input or u == menu.start or u == menu.back_button)
  end
  -- tabs and subtabs aren't d-pad targets (bumpers / triggers switch them)
  local function isTab(u) return u.mudcow_tab_id ~= nil or u.mudcow_subtab == true end
  local function firstButton(menu, kind)
    if kind == 'pause' then return menu.resume end
    if kind == 'new' then
      return newTarget(menu, PAD.new_last) and PAD.new_last or menu.back_button
    end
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
    return U.with(function() for _, u in ipairs(hidden) do u.visible = true end end, game.ui.findUI, menu, dir)
  end
  -- LB / RB: previous / next main tab; LT / RT: previous / next subtab
  local function cycleTab(step, from)
    game.g.audio:call('play', 'click')
    PAD.wait = nil
    openSettings(U.cycle(allTabs(), from, step).id)
  end
  local function cycleSubtab(step)
    if not (tabById(set_tab) or {}).bind then return end
    game.g.audio:call('play', 'click')
    pickBindSubtab(U.cycle(BIND_SUBTABS, bind_sub, step).id)
  end
  -- the tab / subtab actions' buttons (ACT: LB / RB, LT / RT by default)
  local function tabStep(button)
    if button == ACT.pad('tabprev') then return -1 end
    if button == ACT.pad('tabnext') then return 1 end
  end
  local function subStep(button)
    if button == ACT.pad('subprev') then return -1 end
    if button == ACT.pad('subnext') then return 1 end
  end
  -- the same actions' keys (unbound by default)
  SET.tabKey = function(k)
    if not (set_menu and set_menu.is_open) or set_mod or PAD.wait then return false end
    if ACT.isKey('tabprev', k) then cycleTab(-1, set_tab) return true end
    if ACT.isKey('tabnext', k) then cycleTab(1, set_tab) return true end
    if ACT.isKey('subprev', k) then cycleSubtab(-1) return true end
    if ACT.isKey('subnext', k) then cycleSubtab(1) return true end
    return false
  end
  local DIRS = { dpup = 'up', dpdown = 'down', dpleft = 'left', dpright = 'right',
    dpup2 = 'up', dpdown2 = 'down', dpleft2 = 'left', dpright2 = 'right' }
  local pad_held = {}
  PAD.nav = function(gtype, button)
    local menu, kind = ourMenu()
    if not menu then return false end
    local dir = DIRS[button]
    if kind == 'new' and not dir then return false end   -- the game's own
    -- no tab switching while a bind waits for its button
    local tabbing = kind == 'settings' and not set_mod and not PAD.wait and (tabStep(button) or subStep(button))
    if gtype == 'released' then
      pad_held[button] = nil
      return dir ~= nil or tabbing ~= nil
    end
    if tabbing then
      -- the triggers repeat 'pressed' every step while held: once per pull
      if pad_held[button] then return true end
      pad_held[button] = true
      if tabStep(button) then cycleTab(tabStep(button), set_tab) else cycleSubtab(subStep(button)) end
      return true
    end
    if dir then
      -- the stick repeats 'pressed' every step while held: act once per push
      if pad_held[button] then return true end
      pad_held[button] = true
      local cur = game.g.highlighted_ui
      if kind == 'new' and not newTarget(menu, cur) then cur = nil end
      if not cur or not cur.getMenu or cur:getMenu() ~= menu then
        game.g.highlighted_ui = firstButton(menu, kind)
      else
        local nxt = nil
        if kind == 'settings' and (dir == 'up' or dir == 'down') then nxt = rowStep(cur, dir == 'down' and 1 or -1) end
        if not nxt and not (kind == 'settings' and dir == 'up' and cur.mudcow_row and bindTabOpen()) then
          nxt = (kind == 'settings') and findNoTabs(menu, dir) or (game.ui.findUI and game.ui.findUI(menu, dir))
        end
        if nxt and kind == 'new' and not newTarget(menu, nxt) then nxt = nil end
        if nxt then game.g.highlighted_ui = nxt end
      end
      if kind == 'new' then PAD.new_last = game.g.highlighted_ui end
      game.g.highlighted_menu = menu
      return true
    end
    -- Start / Options on a bind slot unbinds that job
    if button == 'start' and kind == 'settings' and not PAD.wait then
      local u = game.g.highlighted_ui
      if u and u.mudcow_pad_job then
        game.g.audio:call('play', 'click')
        ACT.setPad(u.mudcow_pad_job, '')
        return true
      end
      if u and u.mudcow_key_slot then
        game.g.audio:call('play', 'click')
        ACT.setKey(u.mudcow_key_slot[1], u.mudcow_key_slot[2], '')
        return true
      end
    end
    -- the Pause button (wherever it's bound) closes the pause menu; B (Back)
    -- doesn't (her call), it backs out of Settings
    if kind == 'pause' and button == PAD.bindOf('pause') then
      game.g.audio:call('play', 'click')
      PAUSE.resume()
      return true
    end
    if button == 'b' then
      if kind ~= 'pause' then
        game.g.audio:call('play', 'click')
        leaveSettings()
      end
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
    if kind == 'new' then
      if newTarget(menu, cur) then PAD.new_last = cur return end
      game.g.highlighted_ui = firstButton(menu, kind)
      game.g.highlighted_menu = menu
      return
    end
    if not cur or not cur.getMenu or cur:getMenu() ~= menu or cur.visible == false or cur.destroyed or isTab(cur) then
      game.g.highlighted_ui = firstButton(menu, kind)
      game.g.highlighted_menu = menu
    end
  end

  SET.step = function()
    makeSettingsMenu()
    if not set_menu then return end
    local c = game.g.controller.props
    -- whatever opens the game's Settings or Accessibility opens ours instead
    if c.settings and c.settings.is_open then
      c.settings:close()
      openSettings(set_tab)
    end
    if c.a11y and c.a11y.is_open then
      c.a11y:close()
      openSettings('accessibility')
    end
    -- the game's Controls window: our Keybinds tab instead
    if c.controls and c.controls.is_open then
      c.controls:close()
      openSettings('controls')
    end
    local sig = regSignature()
    placeSettings()
    if set_menu.is_open then
      if set_sig ~= sig then buildSettings() end
      syncFrames()
    end
  end
end -- SET

----------------------------------------------------------------------------
-- Core's sprites: her UI pieces (mudcow_ui.png), her icon sheet
-- (mudcow_icons.png, 16 x 16, a row per group: 1 Settings tabs, 2 Keybinds /
-- Gamepad subtabs, 5 shop modes [SHOP.load]) and her glyph sheet (GLYPH)
----------------------------------------------------------------------------
function U.loadSprites(id)
  -- her UI pieces (mudcow_ui.png, 86 x 42, 2026-12-13); hover is her white
  -- outline drawn over a piece (U.HOVER: the game's "frame 2" of it):
  -- the button base (15 x 17 at 20, 1; outline 17 x 19 at 0, 0), the wrench
  -- (cell 21 x 13 at 57, 0; outline at 36, 0), the tab slot in three colours
  -- (cells 22 x 22 at 22 / 43 / 64, 20, the slot at 1, 1; outline at 0, 20)
  tn.class.texture:new('mudcow_ui', id .. '/mudcow_ui.png')
  tn.class.sprite:new('sp_mudcow_button', 'mudcow_ui', 20, 1, 15, 17, 1)
  tn.class.sprite:new('sp_mudcow_button_hover', 'mudcow_ui', 0, 0, 17, 19, 1)
  tn.class.sprite:new('sp_mudcow_gear', 'mudcow_ui', 57, 0, 21, 13, 1)
  tn.class.sprite:new('sp_mudcow_gear_hover', 'mudcow_ui', 36, 0, 21, 13, 1)
  U.HOVER['sp_mudcow_gear'] = 'sp_mudcow_gear_hover'
  for i, n in ipairs({ 'sp_mudcow_tab', 'sp_mudcow_tab_dark', 'sp_mudcow_tab_on' }) do
    tn.class.sprite:new(n, 'mudcow_ui', 22 + (i - 1) * 21, 20, 22, 22, 1)
  end
  tn.class.sprite:new('sp_mudcow_tab_hover', 'mudcow_ui', 0, 20, 22, 22, 1)
  -- the tab buttons' own sprites (their 20 x 20 hover / click box)
  tn.class.sprite:new('sp_mudcow_maintab', 'mudcow_ui', 23, 21, 20, 20, 1)
  tn.class.sprite:new('sp_mudcow_subslot', 'mudcow_ui', 23, 21, 20, 20, 1)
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
  GLYPH.load(id)   -- her glyph sheet (GLYPH.CELLS)
end

----------------------------------------------------------------------------
-- mod events
----------------------------------------------------------------------------

M.load = function(id)
  -- Core's own settings: under its wrench, in the Settings tabs and the
  -- Keybinds window
  local saved = mod.load(CORE_SETTINGS_FILE)
  if type(saved) == 'table' then
    for k, v in pairs(core_cfg) do
      if type(saved[k]) == type(v) then core_cfg[k] = saved[k] end
    end
  end
  U.core_entry = {
    title = 'Mudcow Core', cfg = core_cfg, file = CORE_SETTINGS_FILE,
    items = {
      { key = 'sell_craftingbench', label = 'Hopert Sells Crafting Bench', type = 'toggle',
        tip = 'Hopert sells the Crafting Bench in his Machines tab. Crafting Benches you have already placed always work.' },
      { key = 'hide_local_mark', label = 'Hide Non-Workshop Mod Alert', type = 'toggle',
        tip = 'Hides the yellow (!) the Modding menu shows on mods that were not installed from the Steam Workshop.' },
      { key = 'inv_first', label = 'Inventory Fill Priority', type = 'choice', tab = 'gameplay',
        options = { { value = false, label = 'Hotbar' }, { value = true, label = 'Inventory' } },
        tip = 'Where new items go first. Inventory: they fill the inventory and only go to the hotbar once it is full (a hotbar stack with room is still topped up).' },
      { key = 'auto_refill', label = 'Hotbar Auto-Refill', type = 'toggle', tab = 'gameplay',
        tip = 'When a hotbar stack runs out or a tool breaks, the same item moves in from your inventory (the most worn tool first).' },
      -- in the Gameplay tab and under the wrench (wrench = true)
      { key = 'auto_target', label = 'Auto Target', type = 'toggle', tab = 'gameplay', wrench = true,
        tip = 'With the keyboard and mouse: when the mouse is over nothing, the nearest thing from your frog towards the mouse is highlighted, and Interact acts on it. Clicks still act only on what is under the mouse.' },
      -- at the top of the Gamepad tab
      { key = 'swap_sticks', label = 'Swap Gamepad Sticks', type = 'toggle', tab = 'gamepad',
        tip = 'Move with the right stick and aim / scroll with the left.' },
      { key = 'pad_books', label = 'Gamepad Book Navigation', type = 'choice', tab = 'gamepad',
        options = { { value = 'shortcut', label = 'Shortcut' }, { value = 'bookbar', label = 'Book Bar' } },
        tip = 'Shortcut: the d-pad opens the books. Book Bar: hold Focus Book Bar, move along the bar with the d-pad and open a book with A.' },
    },
    changed = function(key)
      if key == 'sell_craftingbench' then SHOP.reload() end
    end,
  }
  MODMENU.registry()[(tostring(id):gsub('^mods/', ''))] = U.core_entry
  U.loadSprites(id)
  ACT.load()
  KEYS.load()
  MODMENU.load()
  PAUSE.load()
  SHOP.load(id)
  INV.load()
  PAD.load()
  return true
end

-- for the tests: the action table (ACT), wait for a gamepad button for a job, a job's button, a
-- button's glyph sprite, set a job's button (nil = its default), pick a
-- Keybinds subtab
M.act = ACT
M.hop = KEYS.HOP
M.back = function() return KEYS.back() end
M.runAct = function(id, ...) return KEYS.ACTS[id](...) end
M.padMode = function(w) PAD.want = w end
M.ia = KEYS.ia
M.namingKey = function(k) return KEYS.namingKey(k) end
M.patchSaveSettings = function() KEYS.patchSaveSettings() end
M.padAimTarget = function(...) return PAD.aimTarget(...) end
M.padWait = function(id) PAD.wait = id end
M.padBindOf = function(id) return PAD.bindOf(id) end
M.padGlyph = function(b) return PAD.glyph(b) end
M.setPadBind = function(id, button) PAD.setBind(id, button) end
M.setKeyBind = function(act, key) KEYS.setBind(act, key) end
M.markPrompt = function(ui, kind) KEYS.markPrompt(ui, kind) end
M.glyphKey = function(k) local t = GLYPH.keyText(k) return t, GLYPH.keySize(t) end
M.glyphSlot = function(kind, token, opts) return GLYPH.slot(kind, token, 100, 0, opts) end

M.start = function()
  game.g.dev_photo_mode = false   -- never carry photo mode into a newly loaded world
  SHOP.start()
end

M.save = function()
  SHOP.save()
end

M.step = function(dt)
  U.fillLocale()
  PAD.ctx_memo = nil   -- (only ever set while one press is handled)
  SHOP.step()
  KEYS.step(dt)
  KEYS.HOP.step()
  MODMENU.step()
  PAUSE.step()
  SET.step()
  PAD.step()
  INV.step()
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
