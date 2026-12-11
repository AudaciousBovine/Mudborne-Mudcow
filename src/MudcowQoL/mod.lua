-- Mudcow QoL
--
-- Second keybinds: adds a second keyboard (or extra mouse button) binding to
-- every action in the game's Controls menu, which is widened with a second column
-- of key slots. Left click a slot and press a key to bind it, right click to clear.
--
-- Mod settings: the Modding menu is widened and any Mudcow mod with settings gets
-- a gear button beside its tick and cross to change its settings in game.
--
-- Adds Ribbit (Space) and Tongue (right click) to the Controls menu. Ribbit is the
-- game's own action; Tongue is hard-wired to right click in the game, so its
-- binds are kept here and pressing one eats like a right click does.
--
-- Also fixes a vanilla bug: the Controls menu's "Reset Mappings" button never
-- saved, so the old binds came back on restart. It now saves.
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
local settingsMouse, settingsKey   -- defined with the mod settings code below
local flash = {}          -- [ACTION] = time left showing the error state
local block_rclick_eat = false    -- set while a right click goes through the game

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

local function bindOf(act)
  if act == 'TONGUE_MAIN' then return tongueMain() end
  return binds[act]
end

local function inUse(k, except)
  for _, a in ipairs(ACTIONS) do
    local act = a[1]
    if primaryOf(act) == k then return act end
    if act ~= except and binds[act] == k then return act end
  end
  for _, act in ipairs({ 'TONGUE_MAIN', 'TONGUE' }) do
    if act ~= except and bindOf(act) == k then return act end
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
  if token == nil then
    binds[act] = nil         -- for TONGUE_MAIN this means back to right click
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
    if settingsKey(k) then return nil end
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
    -- some game code compares the pressed key against the main bind directly
    -- (the books do), so a second bind is passed on as that action's main key.
    -- Never while rebinding keys, typing, or on the title screen.
    local typing = (game.g.console or '') ~= '' or game.g.remap ~= nil or game.g.game_state ~= 'GAME'
      or (game.g.highlighted_menu and game.g.highlighted_menu.inst
          and (game.g.highlighted_menu.inst.oid == 'sign2' or game.g.highlighted_menu.inst.oid == 'postit'))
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
            return orig_key(p, s, r)
          end
        end
      end
    end
    return orig_key(k, s, r)
  end

  -- mouse
  local orig_mouse = game.event.mouse
  game.event.mouse = function(mtype, x, y, btn, ...)
    if settingsMouse(mtype, btn) then return nil end
    if menuMouse(mtype, btn) then return nil end
    -- Tongue on a mouse button
    if btn and btn >= 2 and mtype == 'pressed' and game.g.game_state == 'GAME' then
      local token = 'mouse' .. tostring(btn)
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

local MENU_W = 262           -- vanilla panel is 185 wide
local COL2 = 60              -- second column sits this far right of the first
local MENU_SLOTS = {
  { 'UP', 134, 5, 's' }, { 'DOWN', 147, 5, 's' }, { 'LEFT', 160, 5, 's' }, { 'RIGHT', 173, 5, 's' },
  { 'INVENTORY', 134, 29, 'd' }, { 'TARGET', 134, 47, 'd' },
  { 'BOOK1', 134, 65, 's' }, { 'BOOK2', 147, 65, 's' }, { 'BOOK3', 160, 65, 's' }, { 'BOOK4', 173, 65, 's' },
  { 'ESCAPE', 134, 89, 'd' }, { 'SHIFT', 134, 107, 'd' }, { 'TRASH', 134, 125, 'd' }, { 'RESPAWN', 134, 143, 'd' },
  { 'SPACE', 134, 161, 'd' }, { 'TONGUE', 134, 179, 'd' },
  -- the Tongue's main bind lives in the first column (5th field: first column)
  { 'TONGUE_MAIN', 134, 179, 'd', true },
}
local EXTRA_H = 36           -- two new rows: Ribbit + Tongue
local VANILLA_BTN_Y = { input = 165, reset = 186, back = 207 }
local menu_mx, menu_my = nil, nil
local menu_layout = nil      -- 'wide' or 'vanilla'

local function controlsMenu()
  return game.g.controller and game.g.controller.props and game.g.controller.props.controls
end

local function keyboardMode()
  return game.g.gamepad ~= true and game.g.gamepad_select ~= true
end

local ARROWS = { up = true, down = true, left = true, right = true }

-- like the game's own buttons: 'd' slots are small (right-aligned) for a single
-- character or arrow key, and long for anything else; empty ones match column one
local function slotSize(slot)
  if slot[4] ~= 'd' then return slot[4] end
  local k = bindOf(slot[1])
  -- an empty second slot takes the shape of the first column's button
  if (k == nil or k == '') and not slot[5] then
    k = slot[1] == 'TONGUE' and tongueMain() or primaryOf(slot[1])
  end
  if k == nil or k == '' or #k == 1 or ARROWS[k] then return 's' end
  return 'l'
end

local function slotRect(slot)
  local size = slotSize(slot)
  local x = slot[2]
  if slot[4] == 'd' and size == 's' then x = 173 end
  local w = size == 's' and 13 or 52
  return menu_mx + x + (slot[5] and 0 or COL2), menu_my + slot[3], w, 15
end

local function slotAt(mx, my)
  if not menu_mx then return nil end
  for _, slot in ipairs(MENU_SLOTS) do
    if inside(mx, my, slotRect(slot)) then return slot end
  end
  return nil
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
    local size = slotSize(slot)
    local spr = size == 's' and 'sp_button_controls_s' or 'sp_button_controls_l'
    local frame = 1
    if inside(mx, my, x, y, w, 15) then frame = 2 end
    if binding == act then frame = 3 end
    if flash[act] and flash[act] > 0 then frame = 4 end
    tn.draw.sprite(spr, frame, x, y)
    if binding ~= act then
      local k = bindOf(act)
      if k == 'up' or k == 'down' or k == 'left' or k == 'right' then
        tn.draw.sprite('sp_keybind_' .. k, 1, x + 4, y + 5)
      elseif k then
        local txt = size == 's' and shortLabel(k) or keyLabel(k)
        tn.draw.text(txt, x, y + 1, nil, nil, w + 1, 'center')
      end
    end
  end
end

local function drawWideBackground(menu, mx, my)
  local L = game.g.locale
  local grey = game.g.colors.font_lbgrey
  tn.draw.sprite('sp_book_overlay', tn.util.ternary(game.g.game_state == 'HOME', 2, 1), 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
  local titlex = math.floor((MENU_W + 2 - 150) / 2)
  tn.draw.sprite('sp_button_name', 1, mx + titlex + 5, my - 18)
  tn.draw.text(L['ui_menu_controls'], mx + titlex, my - 17, nil, nil, 150, 'center')
  tn.draw.slice('sp_tooltip', 2, mx + 1, my, MENU_W, 158 + EXTRA_H)
  local rows = {
    { 'ui_control_label1', 6 }, { 'ui_control_label2', 30 }, { 'ui_control_label3', 48 },
    { 'ui_control_label4', 66 }, { 'ui_control_label5', 90 }, { 'ui_control_label6', 108 },
    { 'ui_control_label7', 126 }, { 'control_map_respawn', 144 },
  }
  table.insert(rows, { 'Ribbit', 162 })
  table.insert(rows, { 'Tongue', 180 })
  for i, r in ipairs(rows) do
    tn.draw.text(L[r[1]] or r[1], mx + 8, my + r[2], grey)
    if i > 1 then
      tn.draw.sprite('sp_settings_divider', 1, mx + 5, my + r[2] - 3, 0, MENU_W - 5, 1)
    end
  end
  tn.draw.sprite('sp_controls_key', 1, mx + 135, my + 19)
  tn.draw.sprite('sp_controls_key', 2, mx + 135, my + 79)
  tn.draw.sprite('sp_controls_key', 1, mx + 135 + COL2, my + 19)
  tn.draw.sprite('sp_controls_key', 2, mx + 135 + COL2, my + 79)
  -- faint line between the two columns
  tn.draw.sprite('sp_settings_divider', 1, mx + 190, my + 4, 0, 1, 150 + EXTRA_H)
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
    if bg == true then
      drawWideBackground(menu, mx, my)
    else
      drawSecondColumn()
    end
  end
end

-- keep the widened menu centred and its bottom buttons centred under it
local function layoutControlsMenu()
  local cm = controlsMenu()
  if not cm then return end
  local want = keyboardMode() and 'wide' or 'vanilla'
  -- the game only shows/hides its own 14 rebind buttons
  if cm.mb_ribbit then cm.mb_ribbit.visible = want == 'wide' end
  if want == 'wide' then
    local rx = math.floor((game.g.game_width - (MENU_W + 5)) / 2)
    local ry = math.floor((game.g.game_height - (200 + EXTRA_H)) / 2)
    if cm.rel_x ~= rx or cm.rel_y ~= ry then cm:relative(rx, ry) end
  end
  if menu_layout ~= want then
    if want == 'vanilla' and menu_layout == 'wide' then
      -- same position the game itself uses for each mode
      local w = game.g.gamepad == true and 305 or 190
      local h = game.g.gamepad == true and 190 or 200
      cm:relative(math.floor((game.g.game_width - w) / 2), math.floor((game.g.game_height - h) / 2))
    end
    menu_layout = want
    local bx = want == 'wide' and math.floor((MENU_W + 2 - 150) / 2) or 20
    for _, name in ipairs({ 'input', 'reset', 'back' }) do
      local b = cm[name]
      local y = VANILLA_BTN_Y[name] + (want == 'wide' and EXTRA_H or 0)
      if b and b.reposition then b:reposition(bx, y) end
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
  if binding then
    if btn >= 3 then
      tryBind('mouse' .. tostring(btn))
      return true
    end
    binding = nil
  end
  return false
end

----------------------------------------------------------------------------
-- Mudcow mod settings (gear on the mod icon in the Modding menu)
--
-- Other mods register with:
--   game.g.mudcow.settings[mod_folder_id] = {
--     title = 'Shown title', cfg = <their live settings table>,
--     file = 'mudcow_settings_<id>.json',
--     items = { { key=, label=, type='toggle'|'number'|'key', min=, max=, step= } },
--     changed = function(key) end   -- optional
--   }
----------------------------------------------------------------------------

local function registry()
  game.g.mudcow = game.g.mudcow or {}
  game.g.mudcow.settings = game.g.mudcow.settings or {}
  return game.g.mudcow.settings
end

local panel = nil            -- registry entry currently open
local panel_title = nil
local panel_key = nil        -- item key waiting for a key press
local PNL_W = 230
local ROW = 18
local pnl_x, pnl_y, pnl_h = 0, 0, 0
local last_reg_count = -1

local function regCount()
  local n = 0
  for _ in pairs(registry()) do n = n + 1 end
  return n
end

local back_y = nil

-- the settings panel sits exactly over the Modding menu (same place and size)
local function panelLayout()
  local menu = game.g.controller and game.g.controller.props.modding
  if menu and menu.x then
    local theight = tn.util.ternary(game.g.steamdeck, 110, 155)
    PNL_W = 210 + 26
    pnl_x = math.floor(menu.x - tn.internals.view.draw_x) + 1
    pnl_y = math.floor(menu.y - tn.internals.view.draw_y)
    pnl_h = theight + 80
    back_y = pnl_y + tn.util.ternary(game.g.steamdeck, 196, 241)
  else
    pnl_h = 12 + #panel.items * ROW + 8
    pnl_x = math.floor((game.g.game_width - PNL_W) / 2)
    pnl_y = math.floor((game.g.game_height - (pnl_h + 24)) / 2)
    back_y = pnl_y + pnl_h + 6
  end
end

local function itemRects(i, it)
  local ry = pnl_y + 10 + (i - 1) * ROW
  local right = pnl_x + PNL_W - 10
  if it.type == 'number' then
    return { minus = { right - 82, ry, 13, 15 }, value = { right - 66, ry, 50, 15 }, plus = { right - 13, ry, 13, 15 } }
  end
  return { main = { right - 52, ry, 52, 15 } }
end

local function backRect()
  -- sit exactly on top of the Modding menu's own Back button
  local menu = game.g.controller and game.g.controller.props.modding
  local back = menu and menu.back
  if back and back.x then
    local w = (back.props.slice and back.props.slice.width) or 145
    local h = (back.props.slice and back.props.slice.height) or 13
    return math.floor(back.x - tn.internals.view.draw_x), math.floor(back.y - tn.internals.view.draw_y), w, h
  end
  return pnl_x - 1 + math.floor((PNL_W - 145) / 2), back_y, 145, 13
end


local function saveEntry(entry)
  local out = {}
  for _, it in ipairs(entry.items) do out[it.key] = entry.cfg[it.key] end
  mod.save(out, entry.file)
end

local function setValue(entry, key, value)
  entry.cfg[key] = value
  saveEntry(entry)
  if entry.changed then entry.changed(key) end
end

local function hit(mx, my, r) return r and inside(mx, my, r[1], r[2], r[3], r[4]) end

local function btn(spr, frame, r, text, col)
  tn.draw.sprite(spr, frame, r[1], r[2])
  if text then tn.draw.text(text, r[1], r[2] + 1, col, nil, r[3] + 1, 'center') end
end

local function drawSettingsPanel()
  panelLayout()
  local mx, my = game.g.mouse.x, game.g.mouse.y
  local L = game.g.locale
  local grey = game.g.colors.font_lbgrey
  tn.draw.sprite('sp_book_overlay', 2, 0, 0, 0, game.g.game_width + 2, game.g.game_height + 2)
  tn.draw.sprite('sp_button_name', 1, pnl_x - 1 + math.floor((PNL_W - 140) / 2), pnl_y - 18)
  tn.draw.text(panel_title or panel.title, pnl_x - 1, pnl_y - 17, nil, nil, PNL_W, 'center')
  -- solid backing so nothing underneath shows through, then the normal panel
  love.graphics.setColor(55 / 255, 87 / 255, 97 / 255, 1)
  love.graphics.rectangle('fill', pnl_x + 1, pnl_y + 1, PNL_W - 2, pnl_h - 2)
  love.graphics.setColor(1, 1, 1, 1)
  tn.draw.slice('sp_tooltip', 2, pnl_x, pnl_y, PNL_W, pnl_h)
  for i, it in ipairs(panel.items) do
    local ry = pnl_y + 10 + (i - 1) * ROW
    tn.draw.text(it.label, pnl_x + 8, ry + 2, grey)
    if i > 1 then tn.draw.sprite('sp_settings_divider', 1, pnl_x + 5, ry - 2, 0, PNL_W - 10, 1) end
    local r = itemRects(i, it)
    local v = panel.cfg[it.key]
    if it.type == 'toggle' then
      btn('sp_button_controls_l', hit(mx, my, r.main) and 2 or 1, r.main, v and 'ON' or 'OFF')
    elseif it.type == 'key' then
      local frame = hit(mx, my, r.main) and 2 or 1
      if panel_key == it.key then frame = 3 end
      local label = (v == nil or v == '') and 'NONE' or keyLabel(v)
      btn('sp_button_controls_l', frame, r.main, panel_key == it.key and '' or label)
    elseif it.type == 'number' then
      btn('sp_button_controls_s', hit(mx, my, r.minus) and 2 or 1, r.minus, '-')
      btn('sp_button_controls_s', hit(mx, my, r.plus) and 2 or 1, r.plus, '+')
      tn.draw.text(tostring(v), r.value[1], r.value[2] + 1, nil, nil, r.value[3], 'center')
    end
  end
  local bx, by, bw, bh = backRect()
  local hov = inside(mx, my, bx, by, bw, bh)
  tn.draw.slice('sp_button', hov and 2 or 1, bx, by, bw, bh)
  tn.draw.sprite('sp_button_decal', hov and 2 or 1, bx + 4, by + 4)
  tn.draw.sprite('sp_button_decal', hov and 4 or 3, bx + bw - 4, by + 4)
  -- same label maths as the game's buttons (ui width/height are the slice + 5)
  local baseline = math.floor((bh + 5) / 2) - 6
  local col = hov and game.g.colors.font_white or (game.g.colors.font_lgrey or game.g.colors.font_white)
  tn.draw.text(L['ui_menu_back'] or 'Back', bx + 1, by + baseline, col, nil, bw + 5, 'center')
end

settingsMouse = function(mtype, btnn)
  if not panel then return false end
  blockEngineClick()
  if mtype ~= 'pressed' then return true end
  panelLayout()
  local mx, my = game.g.mouse.x, game.g.mouse.y
  if panel_key then
    if btnn >= 3 then setValue(panel, panel_key, 'mouse' .. tostring(btnn)) end
    panel_key = nil
    return true
  end
  if btnn ~= 1 then return true end
  for i, it in ipairs(panel.items) do
    local r = itemRects(i, it)
    local v = panel.cfg[it.key]
    if it.type == 'toggle' and hit(mx, my, r.main) then
      setValue(panel, it.key, not v)
      game.g.audio:call('play', 'click')
    elseif it.type == 'key' and hit(mx, my, r.main) then
      panel_key = it.key
    elseif it.type == 'number' then
      local step = it.step or 1
      if hit(mx, my, r.minus) then
        setValue(panel, it.key, math.max(it.min or -math.huge, v - step))
        game.g.audio:call('play', 'click')
      elseif hit(mx, my, r.plus) then
        setValue(panel, it.key, math.min(it.max or math.huge, v + step))
        game.g.audio:call('play', 'click')
      end
    end
  end
  if inside(mx, my, backRect()) then
    game.g.audio:call('play', 'click')
    panel = nil
  end
  return true
end

settingsKey = function(k)
  if not panel then return false end
  if panel_key then
    if k == 'escape' then
      panel_key = nil
    elseif k == 'delete' or k == 'backspace' then
      setValue(panel, panel_key, '')
      panel_key = nil
    else
      setValue(panel, panel_key, k)
      panel_key = nil
    end
  elseif k == 'escape' then
    panel = nil
  end
  return true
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
  if not info.workshop then
    tn.draw.sprite('sp_book_pingy3', 1, sx + 146, sy + 10)
  end
  if info.icon then love.graphics.draw(info.icon, sx + 6, sy + 6) end
  tn.draw.alpha(1)
end

local function modPanelPos()
  local scroll_height = tn.util.ternary(game.g.steamdeck, 95, 155)
  return math.floor((game.g.game_width - MOD_PANEL_W) / 2), math.floor((game.g.game_height - (scroll_height + 100)) / 2)
end

local function patchModdingMenu(id)
  tn.class.texture:new('mudcow_ui', id .. '/mudcow_ui.png')
  tn.class.sprite:new('sp_mudcow_gear', 'mudcow_ui', 0, 0, 21, 13, 2)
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
      tn.draw.sprite('sp_button_name', 1, mx + math.floor((MOD_PANEL_W - 140) / 2), my - 18)
      tn.draw.text(game.g.locale['modding_title'], mx, my - 17, nil, nil, MOD_PANEL_W, 'center')
      tn.draw.text(game.g.locale['modding_desc'], mx + 9, my + 6, game.g.colors.font_grey, nil, MOD_PANEL_W - 6, 'left')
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
      if entry and info.active and info.valid then
        local gear = game.class.ui_button:new(row.ox + 155, row.oy + 7, 'sp_mudcow_gear', m, 'mudcow_settings')
        gear.dont_draw = true
        gear.voffset_x = row.voffset_x
        gear.voffset_y = row.voffset_y
        gear.scripts.click = function()
          game.g.audio:call('play', 'click')
          panel = entry
          panel_title = info.title or entry.title
          panel_key = nil
        end
        table.insert(row.props.buttons, gear)
      end
    end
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
    if menu.back then menu.back:reposition(math.floor((MOD_PANEL_W - 145) / 2), menu.back.oy) end
  end
  if moved or regCount() ~= last_reg_count then
    menu:call('refresh')
  end
end

----------------------------------------------------------------------------
-- mod events
----------------------------------------------------------------------------

M.load = function(id)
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
  return true
end

M.step = function(dt)
  wrapEat()
  layoutControlsMenu()
  layoutModdingMenu()
  for k, v in pairs(flash) do
    flash[k] = v - dt
    if flash[k] <= 0 then flash[k] = nil end
  end
end

M.draw = function(kind)
  if kind == 'ui' and panel then
    love.graphics.push('all')
    love.graphics.setShader()
    drawSettingsPanel()
    love.graphics.pop()
  end
end

return M
