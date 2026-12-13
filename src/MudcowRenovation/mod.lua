-- Mudcow Renovation
-- Adds the Landscaper's Shovel and Renovator's Hammer, plus Sturdy versions of
-- each (durability 300 / 1000, like the vanilla tools they mirror). Each does
-- everything the normal tool does (the game treats any item named shovel... /
-- hammer... as that tool), and can also pick up the world's background props,
-- dropping them as placeable items:
--   Shovels: plant props (plants, bushes, trees, reeds, flowers...)
--   Hammers: everything else (crates, barrels, lamps, rocks, benches...),
--            plus the world's own flooring that a normal hammer refuses
-- The normal shovel and hammer are left completely vanilla.
--
-- Press F8 in game to drop all four at your feet
-- (change or turn off with give_key in settings.json, "" = off).
--
-- All mods share one global environment, so everything here is local.

local M = {}

local cfg = { give_key = 'f8', world_floors = true, restore_on_sleep = false }
-- register with the Mudcow Core settings menu (works without it too:
-- saved values are still applied on load)
local function mudcowSettings(id, title, cfg, items, changed)
  local short = tostring(id):gsub('^mods/', '')
  local file = 'mudcow_settings_' .. short .. '.json'
  local saved = mod.load(file)
  if type(saved) == 'table' then
    for _, it in ipairs(items) do
      local v = saved[it.key]
      if v ~= nil and type(v) == type(cfg[it.key]) then cfg[it.key] = v end
    end
  end
  game.g.mudcow = game.g.mudcow or {}
  game.g.mudcow.settings = game.g.mudcow.settings or {}
  game.g.mudcow.settings[short] = { title = title, cfg = cfg, items = items, file = file, changed = changed }
end

-- the prop tools: what vanilla tool each acts as, and its durability (same as
-- the vanilla tool it mirrors: basic 300, sturdy/reinforced 1000)
local PROP_TOOLS = { shovel_prop = 'shovel', hammer_prop = 'hammer', shovel_prop2 = 'shovel', hammer_prop2 = 'hammer' }
local DURABILITY = { shovel_prop = 300, hammer_prop = 300, shovel_prop2 = 1000, hammer_prop2 = 1000 }
local TOOL_ORDER = { 'shovel_prop', 'shovel_prop2', 'hammer_prop', 'hammer_prop2' }
local SPADE = 'mb_spade'   -- old item from the first version, cleaned up on load
local mod_id = nil
local fresh_world = false

-- things the spade must never touch (matched against the start of the oid)
local BLOCK = {
  'player', 'npc', 'frog', 'critter', 'item', 'spawn', 'teleport', 'room', 'solid',
  'door', 'minidoor', 'exit', 'ladder', 'lift', 'bridge', 'mbridge', 'stepstone',
  'boat', 'pool', 'central', 'pillar', 'pressure', 'resetter', 'perch', 'gateway',
  'pump', 'pflood', 'map', 'sign', 'stonechest', 'tileanim', 'conduit', 'frozen_',
  'dome', 'emitter', 'dtree', 'note', 'void', 'jelly', 'polyp', 'floor', 'ice',
  'seeds', 'acorn', 'sensor', 'override', 'seal', 'metal', 'key', 'trophy', 'bed',
  'tchest', 'flower', 'foliage',
}

local function blocked(oid)
  for _, p in ipairs(BLOCK) do
    if oid:find(p, 1, true) == 1 then return true end
  end
  return false
end

local function canDigDef(def)
  if type(def) ~= 'table' or type(def.oid) ~= 'string' or def.menu then return false end
  if blocked(def.oid) then return false end
  -- props you click for something (the fishing rod pickup, the post-credits
  -- survivors and froglets, the manalyser pickup) must stay put
  if def.interact then return false end
  if def.decor == true then return true end
  return def.category == 'nature' or def.category == 'decoration'
end

local PLANT_PREFIX = { 'plants', 'tree', 'shrub', 'lilypad', 'weed', 'reed', 'seedling', 'flower', 'foliage' }
local function isPlant(def)
  for _, p in ipairs(PLANT_PREFIX) do
    if def.oid:find(p, 1, true) == 1 then return true end
  end
  return def.category == 'nature'
end

-- props that come back from the map file every load unless we remember them
local function mapReloaded(oid)
  return oid:find('plants') == 1 or oid:find('decor') == 1
end

----------------------------------------------------------------------------
-- per-slot data
----------------------------------------------------------------------------

local data = nil
local gone = {}      -- [propKey] = how a removed map prop looked (filled as they're removed)
local settings_file = nil

local function dataName()
  return 'spade_slot' .. tostring((game.g.settings and game.g.settings.file) or '1') .. '.json'
end

local function loadData()
  local d = mod.load(dataName())
  if type(d) ~= 'table' then d = {} end
  if type(d.removed) ~= 'table' then d.removed = {} end
  if type(d.unowned) ~= 'table' then d.unowned = {} end
  if type(d.floors) ~= 'table' then d.floors = {} end   -- what each lifted map floor was
  data = d
end


local function saveData()
  if data then mod.save(data, dataName()) end
end

local function propKey(oid, x, y, layer)
  return oid .. '@' .. tostring(x) .. ',' .. tostring(y) .. ',' .. tostring(layer or 0)
end

-- remember a map prop exactly as the map made it, so it can be put back
local function rememberGone(obj)
  local props = {}
  for k, v in pairs(obj.props or {}) do
    if type(v) ~= 'table' and type(v) ~= 'function' then props[k] = v end
  end
  gone[propKey(obj.oid, obj.x, obj.y, obj.layer)] = {
    oid = obj.oid, x = obj.x, y = obj.y, layer = obj.layer,
    frame = obj.sprite_frame, scale_x = obj.scale_x, disabled = obj.disabled, props = props,
  }
end

----------------------------------------------------------------------------
-- sprites, item icons and text
----------------------------------------------------------------------------

local icon_canvas, icon_next = nil, 0
local silhouette = nil

local function ensureIcon(oid, spr_id)
  local name = 'sp_' .. oid .. '_item'
  if tn.internals.sprites[name] then return true end
  local spr = tn.internals.sprites[spr_id or ''] or tn.internals.sprites['sp_' .. oid]
  if not spr or not spr.frames or type(spr.frames[1]) ~= 'userdata' then return false end
  if not icon_canvas then
    icon_canvas = love.graphics.newCanvas(1024, 1024, { dpiscale = 1 })
    icon_canvas:setFilter('nearest', 'nearest')
    tn.internals.textures['mb_spade_icons'] = { id = 'mb_spade_icons', image = icon_canvas }
    silhouette = love.graphics.newShader([[
      vec4 effect(vec4 c, Image t, vec2 tc, vec2 sc) {
        vec4 p = Texel(t, tc);
        return vec4(1.0, 1.0, 1.0, p.a);
      }
    ]])
  end
  local x = (icon_next % 32) * 32
  local y = math.floor(icon_next / 32) * 16
  if y + 16 > 1024 then return false end
  icon_next = icon_next + 1
  local w, h = spr.width or 16, spr.height or 16
  local s = math.min(1, 14 / w, 14 / h)
  local ox = x + math.floor((16 - w * s) / 2)
  local oy = y + math.floor((16 - h * s) / 2)
  love.graphics.push('all')
  love.graphics.origin()
  love.graphics.setCanvas(icon_canvas)
  love.graphics.setBlendMode('alpha', 'alphamultiply')
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setShader()
  love.graphics.draw(spr.texture, spr.frames[1], ox, oy, 0, s, s)
  love.graphics.setShader(silhouette)
  love.graphics.draw(spr.texture, spr.frames[1], ox + 16, oy, 0, s, s)
  love.graphics.setCanvas()
  love.graphics.pop()
  tn.class.sprite:new(name, 'mb_spade_icons', x, y, 16, 16, 2)
  return true
end

local function prettyName(def)
  local base = def.name
  if type(base) ~= 'string' or base == '' then base = def.oid:gsub('%d+$', '') end
  base = base:gsub('^r_', ''):gsub('^s_', ''):gsub('_', ' ')
  return (base:gsub('^%l', string.upper))
end

local function applyText()
  local L = game.g.locale
  if not L then return end
  L.mb_shovel_marker = true
  local shovel_tip = 'Works like a shovel, and can also dig up plant props like grass tufts, bushes and trees, dropping them as items you can place again.'
  local hammer_tip = 'Works like a hammer, and can also knock loose background props like crates, barrels, lamps and rocks, dropping them as items you can place again.'
  L.shovel_prop_name = "Landscaper's Shovel"
  L.shovel_prop_tooltip = shovel_tip
  L.shovel_prop2_name = "Sturdy Landscaper's Shovel"
  L.shovel_prop2_tooltip = shovel_tip
  L.hammer_prop_name = "Renovator's Hammer"
  L.hammer_prop_tooltip = hammer_tip
  L.hammer_prop2_name = "Sturdy Renovator's Hammer"
  L.hammer_prop2_tooltip = hammer_tip
  for oid, def in pairs(game.g.dictionary) do
    if def.mb_spade_prop then
      if L[oid .. '_name'] == nil then L[oid .. '_name'] = prettyName(def) end
      if L[oid .. '_tooltip'] == nil then L[oid .. '_tooltip'] = 'Dug up with a shovel. Place it wherever you like.' end
    end
  end
end

-- make a prop def behave like a placeable item
local function prepareProp(def)
  if def.revert then return end
  if not tn.internals.sprites['sp_' .. def.oid .. '_item'] then
    if not ensureIcon(def.oid, def.sprite_id) then return end
  end
  def.mb_spade_prop = true
  if def.placeable == nil then def.placeable = def.oid end
  if def.category == nil then def.category = 'decoration' end
end

local function setupProps(id)
  -- keep the old Spade item defined so any left in a save can't crash the game
  tn.class.texture:new('mb_prop_tools', id .. '/prop_tools.png')
  -- (it borrows the Landscaper's Shovel's sprites; it's removed on load anyway)
  tn.class.sprite:new('sp_' .. SPADE .. '_item', 'mb_prop_tools', 0, 0, 16, 16, 2)
  tn.class.sprite:new('sp_mouse_' .. SPADE, 'mb_prop_tools', 64, 0, 16, 16, 1)
  game.g.dictionary[SPADE] = { oid = SPADE, category = 'tools', singular = true }

  tn.class.sprite:new('sp_shovel_prop_item', 'mb_prop_tools', 0, 0, 16, 16, 2)
  tn.class.sprite:new('sp_hammer_prop_item', 'mb_prop_tools', 32, 0, 16, 16, 2)
  tn.class.sprite:new('sp_mouse_shovel_prop', 'mb_prop_tools', 64, 0, 16, 16, 1)
  tn.class.sprite:new('sp_mouse_hammer_prop', 'mb_prop_tools', 80, 0, 16, 16, 1)
  -- sturdy versions: the reinforced heads with the same dark handles
  tn.class.sprite:new('sp_shovel_prop2_item', 'mb_prop_tools', 96, 0, 16, 16, 2)
  tn.class.sprite:new('sp_hammer_prop2_item', 'mb_prop_tools', 128, 0, 16, 16, 2)
  tn.class.sprite:new('sp_mouse_shovel_prop2', 'mb_prop_tools', 160, 0, 16, 16, 1)
  tn.class.sprite:new('sp_mouse_hammer_prop2', 'mb_prop_tools', 176, 0, 16, 16, 1)
  for oid in pairs(PROP_TOOLS) do
    game.g.dictionary[oid] = { oid = oid, category = 'tools', durability = DURABILITY[oid], singular = true }
  end
  for _, def in pairs(game.g.dictionary) do
    if canDigDef(def) then prepareProp(def) end
  end
  applyText()
end

----------------------------------------------------------------------------
-- digging
----------------------------------------------------------------------------

local function giveTools()
  local p = game.g.player
  local off = 0
  for _, oid in ipairs(TOOL_ORDER) do
    local item = game.class.item:new(p.x + off, p.y + 4, oid, 1, { hp = DURABILITY[oid], mhp = DURABILITY[oid] })
    item.layer = p.layer
    item.in_bounds = true
    off = off + 10
  end
end

local function removeOldSpades()
  for _, obj in pairs(tn.internals.objs) do
    if obj and not obj.destroyed and obj.oid == 'item' and obj.props and obj.props.item == SPADE then
      obj:destroy()
    end
  end
  local menus = { game.g.player and game.g.player.menu }
  for _, m in ipairs(menus) do
    if m and m.slots then
      for _, slot in ipairs(m.slots) do
        if slot.props and slot.props.item == SPADE then
          slot:call('clear')
        end
      end
    end
  end
  if game.g.hand and game.g.hand.props.item == SPADE then
    game.g.hand:call('clear')
  end
end


local function canDig(obj)
  if not obj or obj.destroyed or obj.class == 'MENUOBJ' or obj.menu then return false end
  -- the game disables every decor/plant prop so it can't be hovered; that's fine here,
  -- but skip things hidden because they belong to the other world
  if obj.visible == false then return false end
  if obj.disabled and not (obj.props and obj.props.decor) then return false end
  if obj.props and obj.props.frozen then return false end
  return canDigDef(game.g.dictionary[obj.oid])
end

local function propUnderMouse(kind)
  local mx, my = tn.mouse.rx, tn.mouse.ry
  local best = nil
  local inside_rid = game.g.player.props.is_inside and game.g.player.props.rid or nil
  for _, obj in ipairs(tn.internals.activeobjs) do
    if obj.bbox and canDig(obj) and (isPlant(game.g.dictionary[obj.oid]) == (kind == 'shovel'))
    and mx >= obj.x + obj.bbox.l and mx <= obj.x + obj.bbox.l + obj.bbox.w
    and my >= obj.y + obj.bbox.t and my <= obj.y + obj.bbox.t + obj.bbox.h then
      local room_ok = true
      if inside_rid then
        room_ok = obj.props.room ~= nil and obj.props.room.props.rid == inside_rid
      end
      if room_ok and (best == nil or (obj.depth or obj.y) > (best.depth or best.y)) then
        best = obj
      end
    end
  end
  return best
end

local function dig(obj, slot)
  local def = game.g.dictionary[obj.oid]
  local drop = def.revert or obj.oid
  if drop == obj.oid and not tn.internals.sprites['sp_' .. drop .. '_item'] then
    prepareProp(def)
    applyText()
  end
  local item = game.class.item:new(obj.x, obj.y, drop, 1, {})
  item.layer = game.g.player.layer
  item.in_bounds = true
  if mapReloaded(obj.oid) and data and not obj.props.mb_placed then
    data.removed[propKey(obj.oid, obj.x, obj.y, obj.layer)] = true
    rememberGone(obj)
    saveData()
  end
  game.g.audio:call('play', 'plop')
  if slot then slot:call('use') end
  obj:destroy()
  game.g.highlighted_obj = nil
end

-- plants are never written to the vanilla save, so remember the ones you place
local function collectPlaced()
  local list = {}
  for _, obj in pairs(tn.internals.objs) do
    if obj and not obj.destroyed and obj.props and obj.props.mb_placed then
      table.insert(list, {
        o = obj.oid, x = obj.x, y = obj.y, l = obj.layer, f = obj.sprite_frame,
        a = obj.props.awake_only == true, d = obj.props.dream_only == true,
      })
    end
  end
  return list
end

local function restorePlaced()
  if not data or type(data.placed) ~= 'table' then return end
  local existing = {}
  for _, obj in pairs(tn.internals.objs) do
    if obj and not obj.destroyed and obj.props and obj.props.mb_placed then
      existing[propKey(obj.oid, obj.x, obj.y, obj.layer)] = true
    end
  end
  for _, p in ipairs(data.placed) do
    local def = game.g.dictionary[p.o]
    if def and not existing[propKey(p.o, p.x, p.y, p.l)] then
      local cls = game.class[def.oid] or game.class.obj
      local inst = cls:new(p.x, p.y, def, p.l)
      if inst then
        inst.layer = p.l or 0
        if p.f then inst.sprite_frame = p.f end
        inst.props.mb_placed = true
        inst.props.awake_only = p.a
        inst.props.dream_only = p.d
        local hidden = (p.a and game.g.world == 'dream') or (p.d and game.g.world == 'awake')
        inst.visible = not hidden
        inst.disabled = hidden
      end
    end
  end
end

----------------------------------------------------------------------------
-- flooring the game marks as "owned" (part of the map)
----------------------------------------------------------------------------

local OWNED = { [11] = true, [1590] = true }

local function isOwned(tx, ty)
  return OWNED[game.g.tilesets.floor0_col:getval(tx, ty)] or OWNED[game.g.tilesets.floor1_col:getval(tx, ty)]
end

-- the marker lives in the map's collision layers, which reload every time,
-- so cleared spots are remembered and cleared again on load
local function clearOwned(tx, ty)
  for _, name in ipairs({ 'floor0_col', 'floor1_col' }) do
    local tm = game.g.tilesets[name]
    if tm and OWNED[tm:getval(tx, ty)] then tm:draw(tx, ty, 1) end
  end
end

local function hammerFloor(slot)
  local fid = game.g.highlighted_floor
  local def = fid and game.g.dictionary[fid]
  if not def or not (def.floor or def.carpet) then return false end
  local tx = math.floor((game.g.mouse.x + game.g.camera.draw_x) / 16)
  local ty = math.floor((game.g.mouse.y + game.g.camera.draw_y) / 16)
  if not cfg.world_floors then return false end
  if not isOwned(tx, ty) then return false end   -- normal flooring: let the hammer code do it
  local layer = tn.util.ternary(game.g.player.layer == 1 or game.g.player.props.is_inside, 'floor2', 'floor')
  local key = tostring(tx) .. ',' .. tostring(ty)
  -- note what was here so "Restore" can put it back
  if data and not data.floors[key] then
    data.floors[key] = {
      l = layer, t = game.g.tilesets[layer]:getval(tx, ty),
      c0 = game.g.tilesets.floor0_col:getval(tx, ty), c1 = game.g.tilesets.floor1_col:getval(tx, ty),
    }
  end
  game.g.tilesets[layer]:draw(tx, ty, 1)
  game.collision.updateTile(game.g.tilesets[layer], tx, ty, true)
  clearOwned(tx, ty)
  if data then
    data.unowned[key] = true
    saveData()
  end
  local item = game.class.item:new(tx * 16, ty * 16, def.revert or fid, 1, {})
  item.in_bounds = true
  game.g.audio:call('play', 'hammer')
  if slot then slot:call('use') end
  return true
end

local function applyUnowned()
  if not data then return end
  for key in pairs(data.unowned) do
    local tx, ty = key:match('^(%-?%d+),(%-?%d+)$')
    if tx then clearOwned(tonumber(tx), tonumber(ty)) end
  end
end

local function applyRemovals()
  if not data then return end
  local hits = {}
  for _, obj in pairs(tn.internals.objs) do
    if obj and not obj.destroyed and obj.oid and mapReloaded(obj.oid)
    and data.removed[propKey(obj.oid, obj.x, obj.y, obj.layer)] then
      table.insert(hits, obj)
    end
  end
  for _, obj in ipairs(hits) do
    rememberGone(obj)
    obj:destroy()
  end
end

----------------------------------------------------------------------------
-- restore: put removed map props and lifted map floors back (next sleep)
----------------------------------------------------------------------------

local function restoreProps()
  local n = 0
  for key in pairs(data.removed) do
    local rec = gone[key]
    local def = rec and game.g.dictionary[rec.oid]
    if def then
      local cls = game.class[def.oid] or game.class.obj
      local inst = cls:new(rec.x, rec.y, def, rec.layer)
      if inst then
        inst.layer = rec.layer or 0
        if inst.props then
          for k, v in pairs(rec.props) do inst.props[k] = v end
        end
        if rec.frame then inst.sprite_frame = rec.frame end
        if rec.scale_x then inst.scale_x = rec.scale_x end
        inst.disabled = rec.disabled
        local p = inst.props or {}
        if p.dream_only then inst.visible = game.g.world == 'dream'; inst.disabled = game.g.world ~= 'dream' end
        if p.awake_only then inst.visible = game.g.world == 'awake'; inst.disabled = game.g.world ~= 'awake' end
        n = n + 1
      end
    end
    -- either way it's no longer removed: the map brings it back on the next load too
    data.removed[key] = nil
    gone[key] = nil
  end
  return n
end

local function restoreFloors()
  local n = 0
  for key, rec in pairs(data.floors) do
    local tx, ty = key:match('^(%-?%d+),(%-?%d+)$')
    tx, ty = tonumber(tx), tonumber(ty)
    local tm = tx and game.g.tilesets[rec.l]
    if tm then
      tm:draw(tx, ty, rec.t)
      game.collision.updateTile(tm, tx, ty, true)
      if rec.c0 then game.g.tilesets.floor0_col:draw(tx, ty, rec.c0) end
      if rec.c1 then game.g.tilesets.floor1_col:draw(tx, ty, rec.c1) end
      data.unowned[key] = nil
      n = n + 1
    end
  end
  data.floors = {}
  return n
end

-- the toggle is one-shot: it runs on the next sleep and switches itself off
local function restoreIfAsked()
  if not cfg.restore_on_sleep or not data then return end
  cfg.restore_on_sleep = false
  if settings_file then
    mod.save({ give_key = cfg.give_key, world_floors = cfg.world_floors, restore_on_sleep = false }, settings_file)
  end
  restoreProps()
  restoreFloors()
  saveData()
end

local function patchEvents()
  -- sleeping (bed or hibernator) and communing both count as "next sleep"
  for _, name in ipairs({ 'setTime', 'setDreaming' }) do
    local orig = game.world[name]
    if orig then
      game.world[name] = function(...)
        restoreIfAsked()
        return orig(...)
      end
    end
  end

  local orig_mouse = game.event.mouse
  game.event.mouse = function(mtype, x, y, btn, ...)
    if mtype == 'pressed' and btn == 1 and game.g.game_state == 'GAME' and game.g.player
    and not game.g.cutscene and game.g.highlighted_menu == nil and game.g.highlighted_ui == nil
    and game.g.mouse.props.in_range then
      local slot = game.g.player:call('equipped')
      local kind = slot and PROP_TOOLS[slot.props.item]
      if kind then
        -- anything the normal tool (or a normal click) handles stays vanilla
        local h = game.g.highlighted_obj
        local vanilla = false
        if h and not h.destroyed then
          local hd = game.g.dictionary[h.oid]
          vanilla = game.ui.checkTool(hd, kind) or h.class == 'MENUOBJ' or h.oid == 'item'
            or h.oid == 'frog' or h.oid == 'player' or h.oid:find('npc') == 1
        end
        if not vanilla then
          local target = propUnderMouse(kind)
          if target then
            dig(target, slot)
            game.g.mouse.props.held = false
            return nil
          end
          if kind == 'hammer' and h == nil and hammerFloor(slot) then
            game.g.mouse.props.held = false
            return nil
          end
        end
      end
    end
    -- notice plants/decor being placed so they survive a reload
    local before = game.g.highlighted_obj
    local eq = nil
    if mtype == 'pressed' and game.g.game_state == 'GAME' and game.g.player then
      local slot = game.g.player:call('equipped')
      eq = slot and slot.props.item
    end
    local res = orig_mouse(mtype, x, y, btn, ...)
    local inst = game.g.highlighted_obj
    if eq and inst and inst ~= before and inst.oid == eq and mapReloaded(inst.oid) and inst.props then
      inst.props.mb_placed = true
    end
    return res
  end

  local orig_key = game.event.key
  game.event.key = function(k, sc, r)
    if cfg.give_key ~= '' and k == cfg.give_key and game.g.game_state == 'GAME' and game.g.player
    and (game.g.console or '') == '' then
      giveTools()
      return nil
    end
    return orig_key(k, sc, r)
  end

  local orig_resetGame = game.world.resetGame
  game.world.resetGame = function(clear_foliage, ...)
    if clear_foliage == true then fresh_world = true end
    return orig_resetGame(clear_foliage, ...)
  end
end

----------------------------------------------------------------------------
-- shops (through Quality Of Life): the prop tools are crafted from the vanilla
-- tool plus logs, at the vendor who sells that tool and on the Crafting Bench
----------------------------------------------------------------------------

local SHOP_CRAFTS = {
  { 'hopert', { item = 'hammer_prop', craft = { { 'hammer1', 1 }, { 'log', 5 } } } },
  { 'ribbert', { item = 'shovel_prop', craft = { { 'shovel1', 1 }, { 'log', 5 } } } },
  { 'kroaka', { item = 'hammer_prop2', craft = { { 'hammer2', 1 }, { 'log', 10 } } } },
  { 'kroaka', { item = 'shovel_prop2', craft = { { 'shovel2', 1 }, { 'log', 10 } } } },
}

local function registerShops(id)
  game.g.mudcow = game.g.mudcow or {}
  game.g.mudcow.shops = game.g.mudcow.shops or {}
  game.g.mudcow.shops[tostring(id):gsub('^mods/', '')] = function(shop)
    for _, c in ipairs(SHOP_CRAFTS) do
      shop.add(c[1], 'tool', c[2])
      shop.add('craftingbench', 'tool', c[2])
    end
  end
end

----------------------------------------------------------------------------
-- mod events
----------------------------------------------------------------------------

M.load = function(id)
  mod_id = id
  local raw = mod.read(id, 'settings.json')
  if raw then
    local ok, d = pcall(tn.internals.json.decode, raw)
    if ok and type(d) == 'table' then
      if type(d.give_key) == 'string' then cfg.give_key = d.give_key:lower() end
    end
  end
  mudcowSettings(id, 'Mudcow Renovation', cfg, {
    { key = 'give_key', label = 'Spawn tools key', type = 'key',
      tip = 'Key that gives you all four Renovation tools.' },
    { key = 'world_floors', label = 'Hammer lifts map floors', type = 'toggle',
      tip = "The Renovator's Hammer can also lift the floors that came with the map, not only ones you placed." },
    { key = 'restore_on_sleep', label = 'Restore props + floors on next sleep', type = 'toggle',
      tip = 'Next time you sleep, every prop and map floor you took is put back. Turns itself off afterwards.' },
  })
  settings_file = 'mudcow_settings_' .. tostring(id):gsub('^mods/', '') .. '.json'
  setupProps(id)
  patchEvents()
  registerShops(id)
  return true
end

M.start = function()
  if fresh_world then
    fresh_world = false
    data = { removed = {}, unowned = {}, floors = {} }
    gone = {}
  else
    loadData()
  end
  applyText()
  applyRemovals()
  if cfg.world_floors then applyUnowned() end
  restorePlaced()
  removeOldSpades()
  saveData()
end

M.save = function()
  if data then
    data.placed = collectPlaced()
    saveData()
  end
end

M.tick = function()
  -- language changes rebuild the text table
  if game.g.locale and game.g.locale.mb_shovel_marker == nil then applyText() end
end

return M
