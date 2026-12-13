-- Mudcow Persistent Nature
-- * Insects no longer vanish when they go off screen.
--   (They still clear on sleep / time skips and when swapping dream <-> awake, like vanilla.)
-- * Natural mushrooms no longer despawn when the climate conditions change.
-- * Natural mushrooms survive dream <-> awake swaps, sleeping, and save + reload.
--
-- All mods share one global environment, so everything here is local.

local M = {}

-- defaults, overridable via settings.json in this folder
local cfg = {
  insects_stay = true,
  mushrooms_stay = true,
  -- insects only count towards the vanilla per-type spawn limit if they are
  -- within this many pixels of you, so new ones keep appearing as you explore
  nearby_radius = 480,
  -- hard ceiling on insects alive at once; the furthest ones are removed past this
  max_insects = 400,
}

local mod_id = nil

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
local applied = {}      -- [slot] = true once saved mushrooms were restored this session
local fresh_world = false

local function critterDeactivate(self)
  if cfg.insects_stay then return end
  if not self.props.zen then self:destroy() end
end

local function slot()
  return tostring((game.g.settings and game.g.settings.file) or '1')
end

local function dataName()
  return 'lingering_wildlife_slot' .. slot() .. '.json'
end

local function isCritter(obj)
  return obj and obj.oid and not obj.destroyed and obj.oid:find('critter') == 1
end

----------------------------------------------------------------------------
-- INSECTS
----------------------------------------------------------------------------

local function countCritters(near_only)
  local counts = { total = 0 }
  local px, py = 0, 0
  if game.g.player then px, py = game.g.player.x, game.g.player.y end
  local r = cfg.nearby_radius
  for _, obj in pairs(tn.internals.objs) do
    if isCritter(obj) then
      if not near_only or (math.abs(obj.x - px) <= r and math.abs(obj.y - py) <= r) then
        counts[obj.oid] = (counts[obj.oid] or 0) + 1
        counts.total = counts.total + 1
      end
    end
  end
  return counts
end

local function trimCritters()
  if game.g.critters.total <= cfg.max_insects or not game.g.player then return end
  local px, py = game.g.player.x, game.g.player.y
  local list = {}
  for _, obj in pairs(tn.internals.objs) do
    if isCritter(obj) then
      local dx, dy = obj.x - px, obj.y - py
      table.insert(list, { obj = obj, d = dx * dx + dy * dy })
    end
  end
  table.sort(list, function(a, b) return a.d > b.d end)
  local extra = #list - cfg.max_insects
  for i = 1, extra do
    list[i].obj:destroy()
  end
  game.g.critters = countCritters(false)
end

local function patchInsects()
  -- vanilla: critters destroy themselves in deactivate() when they leave the view
  game.class.critter.deactivate = critterDeactivate
  -- critters made before this mod loaded already copied the old script
  for _, obj in pairs(tn.internals.objs) do
    if isCritter(obj) and obj.scripts then
      obj.scripts.deactivate = critterDeactivate
    end
  end

  -- spawn limits are per insect type; only count the ones near the player so
  -- insects left behind elsewhere don't stop new ones appearing
  local orig_spawn = game.world.spawnCritters
  game.world.spawnCritters = function(...)
    if not game.g.player or not cfg.insects_stay then return orig_spawn(...) end
    game.g.critters = countCritters(true)
    local res = orig_spawn(...)
    game.g.critters = countCritters(false)
    trimCritters()
    return res
  end
end

----------------------------------------------------------------------------
-- MUSHROOMS
----------------------------------------------------------------------------

local function recountMushrooms()
  local spawns = {}
  for i = 1, #game.g.mushspawns do
    local obj = game.g.mushspawns[i]
    if obj and not obj.destroyed and obj.props.moid ~= '' then
      spawns[obj.props.moid] = (spawns[obj.props.moid] or 0) + 1
    end
  end
  game.g.spawns = spawns
end

-- copy of game.world.spawnMushrooms without the "conditions no longer match" despawn
local function spawnMushrooms()
  if game.g.paused then return nil end

  -- vanilla never lowers the count when you pick one, so keep it honest
  recountMushrooms()

  for i = 1, #game.g.mushspawns do
    local obj = game.g.mushspawns[i]
    if obj.in_bounds and not obj.props.covered then
      local temperature, moisture = game.world.getClimate(game.g.tod, obj.props.type, obj.props.type == 'inside', obj)

      if obj.props.moid == '' then
        local options = {}
        for m = 1, game.g.mushroom_total do
          local conditions = game.g.dictionary['mushroom' .. tostring(m)].conditions
          local bonus_pass = true
          if m == 13 and game.g.weather then bonus_pass = false end
          if conditions[1] == temperature and conditions[2] == moisture
          and conditions[3] == game.g.world and conditions[4] == obj.props.type
          and (conditions[5] == game.g.tod or conditions[5] == 'any') and bonus_pass then
            table.insert(options, tostring(m))
          end
        end
        local opt = tn.util.ternary(#options == 0, nil, options[love.math.random(1, #options)])
        local chance = 20
        if game.g.settings.a11y.remove_rng then chance = 100 end
        if opt ~= nil then
          local key = 'mushroom' .. opt
          if game.g.spawns[key] == nil then game.g.spawns[key] = 0 end
          if game.g.spawns[key] < 20 and love.math.random(100) < chance then
            obj.props.moid = key
            if obj.in_bounds then
              game.g.psystem_aobj:createRegion(obj.props.moid, obj.x + 2, obj.y + 2, 12, 5, 3)
            end
            obj.disabled = false
            game.g.spawns[key] = game.g.spawns[key] + 1
          end
        end
      else
        -- bloom while conditions match; never despawn
        local def = game.g.dictionary[obj.props.moid]
        if def and obj.props.blooming == false then
          local conditions = def.conditions
          local chance = 20
          if game.g.settings.a11y.remove_rng then chance = 80 end
          if conditions[1] == temperature and conditions[2] == moisture
          and conditions[3] == game.g.world and conditions[4] == obj.props.tile
          and (conditions[5] == game.g.tod or conditions[5] == 'any')
          and love.math.random(100) < chance then
            obj.props.blooming = true
            obj.disabled = false
          end
        end
      end
    end
  end
end

local function snapshotMushrooms()
  local snap = {}
  for i = 1, #game.g.mushspawns do
    local obj = game.g.mushspawns[i]
    if obj and not obj.destroyed and obj.props.moid ~= '' then
      table.insert(snap, { obj = obj, moid = obj.props.moid, blooming = obj.props.blooming })
    end
  end
  return snap
end

local function restoreSnapshot(snap)
  for _, s in ipairs(snap) do
    if not s.obj.destroyed then
      s.obj.props.moid = s.moid
      s.obj.props.blooming = s.blooming
      s.obj.disabled = false
    end
  end
  recountMushrooms()
end

local function saveMushrooms()
  local list = {}
  for i = 1, #game.g.mushspawns do
    local obj = game.g.mushspawns[i]
    if obj and not obj.destroyed and obj.props.moid ~= '' then
      table.insert(list, { x = obj.x, y = obj.y, l = obj.layer, m = obj.props.moid, b = obj.props.blooming })
    end
  end
  mod.save({ mushrooms = list }, dataName())
end

local function loadMushrooms()
  local data = mod.load(dataName())
  if not data or not data.mushrooms then return end
  local index = {}
  for i = 1, #game.g.mushspawns do
    local obj = game.g.mushspawns[i]
    if obj and not obj.destroyed then
      index[tostring(obj.x) .. ',' .. tostring(obj.y) .. ',' .. tostring(obj.layer)] = obj
    end
  end
  for _, m in ipairs(data.mushrooms) do
    local obj = index[tostring(m.x) .. ',' .. tostring(m.y) .. ',' .. tostring(m.l)]
    if obj and game.g.dictionary[m.m] then
      obj.props.moid = m.m
      obj.props.blooming = m.b == true
      obj.disabled = false
    end
  end
  recountMushrooms()
end

local function patchMushrooms()
  local orig_spawnMushrooms = game.world.spawnMushrooms
  game.world.spawnMushrooms = function(...)
    if cfg.mushrooms_stay then return spawnMushrooms(...) end
    return orig_spawnMushrooms(...)
  end

  -- swapping worlds wipes every mushroom; put them back afterwards
  local orig_setWorld = game.world.setWorld
  game.world.setWorld = function(...)
    if not cfg.mushrooms_stay then return orig_setWorld(...) end
    local snap = snapshotMushrooms()
    local res = orig_setWorld(...)
    restoreSnapshot(snap)
    return res
  end

  -- loading another save slot: allow a restore on the next start
  local orig_loadFromSave = game.world.loadFromSave
  game.world.loadFromSave = function(...)
    applied = {}
    return orig_loadFromSave(...)
  end

  -- brand new world: forget anything saved for this slot
  local orig_resetGame = game.world.resetGame
  game.world.resetGame = function(clear_foliage, ...)
    if clear_foliage == true then fresh_world = true end
    applied = {}
    return orig_resetGame(clear_foliage, ...)
  end
end

----------------------------------------------------------------------------
-- MOD EVENTS
----------------------------------------------------------------------------

M.load = function(id)
  mod_id = id
  local raw = mod.read(id, 'settings.json')
  if raw then
    local ok, data = pcall(tn.internals.json.decode, raw)
    if ok and type(data) == 'table' then
      for k, v in pairs(data) do
        if cfg[k] ~= nil and type(v) == type(cfg[k]) then cfg[k] = v end
      end
    end
  end
  mudcowSettings(id, 'Mudcow Persistent Nature', cfg, {
    { key = 'insects_stay', label = 'Insects stay off-screen', type = 'toggle',
      tip = 'Insects no longer vanish when they leave the screen.' },
    { key = 'mushrooms_stay', label = 'Mushrooms stay', type = 'toggle',
      tip = 'Wild mushrooms stay through world swaps, sleep and reloading.' },
    { key = 'nearby_radius', label = 'Insect spawn radius', type = 'number', min = 160, max = 1600, step = 80,
      tip = 'Only insects this close to you count toward the spawn limits, so new ones keep appearing around you.' },
    { key = 'max_insects', label = 'Max insects', type = 'number', min = 50, max = 2000, step = 50,
      tip = 'Most insects kept in the world. Past this, the ones farthest from you are removed.' },
  })
  patchInsects()
  patchMushrooms()
  return true
end

M.start = function()
  local s = slot()
  if fresh_world then
    fresh_world = false
    mod.save({ mushrooms = {} }, dataName())
    applied[s] = true
    return
  end
  if not applied[s] then
    applied[s] = true
    if cfg.mushrooms_stay then loadMushrooms() end
  end
end

M.save = function()
  if cfg.mushrooms_stay then saveMushrooms() end
end

return M
