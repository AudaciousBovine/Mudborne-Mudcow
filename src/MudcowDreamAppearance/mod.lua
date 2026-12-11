-- Mudcow Dream Appearance
-- Pick your frog's colours from a full colour picker. Press F7 in game to open it.
--
-- Skin: you pick one colour, the light and shadow shades are worked out from it.
-- Blush: the cheek colour.
-- Underbelly / Overalls: one pick, every shade the sprites use is worked out from it.
-- Eyes / Dream eyes: the pupils while awake, the eye glow while dreaming.
-- Sclera: the whites around the pupils (the awake frog only has these).
-- Mouth: the mouth line (drawn in the outline colour, so it's found by position).
-- Tongue: the tongue while eating and when it shoots out, shaded from your pick.
--
-- Skin and blush are stored in your save like the vanilla colours. The rest are
-- painted into the player sprites and stored per save slot in mods/data.
--
-- All mods share one global environment, so everything here is local.

local M = {}

local cfg = { open_key = 'f7' }

-- register with the Mudcow QoL settings menu (works without it too:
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

local TARGETS = { 'skin', 'blush', 'belly', 'overalls', 'tongue', 'eyes', 'deyes', 'sclera', 'mouth' }
local LABELS = {
  skin = 'Skin', blush = 'Blush', belly = 'Underbelly', overalls = 'Overalls',
  eyes = 'Eyes', deyes = 'Dream eyes', sclera = 'Sclera', mouth = 'Mouth', tongue = 'Tongue',
}
-- parts painted into the spritesheets (skin + blush use the game's palette instead)
local PAINTED = { eyes = true, deyes = true, sclera = true, belly = true, overalls = true, mouth = true, tongue = true }
-- parts that only exist in one world
local ONLY_WORLD = { eyes = 'awake', deyes = 'dream', sclera = 'awake' }
-- the game's own colour for each painted part (what 'Reset' goes back to)
local DEFAULT_RGB = {
  eyes = { 32, 48, 54 }, deyes = { 203, 219, 252 }, sclera = { 233, 230, 226 },
  belly = { 233, 230, 226 }, overalls = { 99, 80, 99 }, mouth = { 32, 48, 54 }, tongue = { 204, 102, 119 },
}
-- shaded parts: every original shade is scaled from this reference colour
local SHADE_REF = { belly = { 233, 230, 226 }, overalls = { 99, 80, 99 }, tongue = { 204, 102, 119 } }

local open = false
local target = 'skin'
local hsv = { skin = { 0.45, 0.4, 0.43 }, blush = { 0.97, 0.5, 0.8 } }
local drag = nil
local eyes_dirty = false
local custom = {}           -- [part] = {r,g,b} 0-255, missing = the game's own
local painted = false
local eye_mask = nil
local sheet_data = nil      -- [world] = ImageData copy of each spritesheet
local mask_box = nil        -- bounds of all painted pixels
local region = nil          -- reused upload buffer the size of mask_box
local live_dirty = false    -- a painted part changed and needs repainting this frame
local fresh_world = false

local sv_img, sv_hue = nil, -1
local hue_img = nil

-- layout
local PW, PH = 256, 148
local px, py = 0, 0
local SV = { x = 8, y = 46, w = 72, h = 72 }
local HUE = { x = 84, y = 46, w = 10, h = 72 }

----------------------------------------------------------------------------
-- colour maths
----------------------------------------------------------------------------

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end

local function hsvToRgb(h, s, v)
  h = (h % 1) * 6
  local i = math.floor(h)
  local f = h - i
  local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
  local r, g, b
  if i == 0 then r, g, b = v, t, p
  elseif i == 1 then r, g, b = q, v, p
  elseif i == 2 then r, g, b = p, v, t
  elseif i == 3 then r, g, b = p, q, v
  elseif i == 4 then r, g, b = t, p, v
  else r, g, b = v, p, q end
  return r, g, b
end

local function rgbToHsv(r, g, b)
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local d = mx - mn
  local h = 0
  if d > 0 then
    if mx == r then h = ((g - b) / d) % 6
    elseif mx == g then h = (b - r) / d + 2
    else h = (r - g) / d + 4 end
    h = h / 6
  end
  local s = mx == 0 and 0 or d / mx
  return h, s, mx
end

local function rgbToHsl(r, g, b)
  local mx, mn = math.max(r, g, b), math.min(r, g, b)
  local l = (mx + mn) / 2
  local d = mx - mn
  local h, s = 0, 0
  if d > 0 then
    s = l > 0.5 and d / (2 - mx - mn) or d / (mx + mn)
    if mx == r then h = ((g - b) / d) % 6
    elseif mx == g then h = (b - r) / d + 2
    else h = (r - g) / d + 4 end
    h = h / 6
  end
  return h, s, l
end

local function hslToRgb(h, s, l)
  if s == 0 then return l, l, l end
  local function hue2rgb(p, q, t)
    t = t % 1
    if t < 1 / 6 then return p + (q - p) * 6 * t end
    if t < 1 / 2 then return q end
    if t < 2 / 3 then return p + (q - p) * (2 / 3 - t) * 6 end
    return p
  end
  local q = l < 0.5 and l * (1 + s) or l + s - l * s
  local p = 2 * l - q
  return hue2rgb(p, q, h + 1 / 3), hue2rgb(p, q, h), hue2rgb(p, q, h - 1 / 3)
end

local function to255(r, g, b)
  return { math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), 1 }
end

-- shade offsets measured from the game's default frog green
-- (light is a touch brighter and warmer, shadow darker and cooler)
local function skinShades(r, g, b)
  local h, s, l = rgbToHsl(r, g, b)
  local lr, lg, lb = hslToRgb((h - 8 / 360) % 1, clamp(s * 0.9, 0, 1), clamp(l + 0.055, 0.04, 0.97))
  local dr, dg, db = hslToRgb((h + 15 / 360) % 1, clamp(s * 1.05, 0, 1), clamp(l - 0.105, 0.02, 0.9))
  return to255(lr, lg, lb), to255(r, g, b), to255(dr, dg, db)
end

local function hex(c)
  return string.format('#%02x%02x%02x', c[1], c[2], c[3])
end

----------------------------------------------------------------------------
-- palette
----------------------------------------------------------------------------

local function copyCol(c) return { c[1], c[2], c[3], c[4] or 1 } end

local function sendPalette(pal)
  for i = 1, 6 do
    game.g.shader_player:sendColor('pal' .. i, tn.util.RGBToLove(pal[i]))
  end
end

local function applySkin()
  local r, g, b = hsvToRgb(hsv.skin[1], hsv.skin[2], hsv.skin[3])
  local light, mid, dark = skinShades(r, g, b)
  local pal = game.g.player.props.palette
  local new = { light, mid, dark, copyCol(mid), copyCol(dark), copyCol(pal[6]) }
  game.g.player.props.palette = new
  sendPalette(new)
end

local function applyBlush()
  local r, g, b = hsvToRgb(hsv.blush[1], hsv.blush[2], hsv.blush[3])
  local pal = game.g.player.props.palette
  local new = {}
  for i = 1, 5 do new[i] = copyCol(pal[i]) end
  new[6] = to255(r, g, b)
  game.g.player.props.palette = new
  sendPalette(new)
end

local function syncFromPalette()
  local pal = game.g.player and game.g.player.props.palette
  if not pal then return end
  local m, c = pal[2], pal[6]
  hsv.skin = { rgbToHsv(m[1] / 255, m[2] / 255, m[3] / 255) }
  hsv.blush = { rgbToHsv(c[1] / 255, c[2] / 255, c[3] / 255) }
  for t in pairs(PAINTED) do
    local c = custom[t] or DEFAULT_RGB[t]
    hsv[t] = { rgbToHsv(c[1] / 255, c[2] / 255, c[3] / 255) }
  end
end

----------------------------------------------------------------------------
-- eyes: recolour the eye pixels in the awake + dream spritesheets
----------------------------------------------------------------------------

local EYE_DREAM = { 203, 219, 252 }   -- the dream sheet's eye glow, unique to the eyes
local LIGHT = { 233, 230, 226 }       -- sclera (awake, beside the pupils) + underbelly
local SHADOW = { 207, 204, 202 }      -- underbelly shadow
local OVERALLS = {                    -- every overalls shade, awake and dream
  [125 * 65536 + 96 * 256 + 110] = true, [99 * 65536 + 80 * 256 + 99] = true,
  [79 * 65536 + 67 * 256 + 86] = true, [69 * 65536 + 56 * 256 + 77] = true,
  [59 * 65536 + 50 * 256 + 69] = true,
}
local OUTLINE = { awake = { 32, 48, 54 }, dream = { 39, 31, 69 } }
-- tongue + its shadow; the light pink is also hand-drawn on the cheering cheeks,
-- so it only counts in frames that also have the shadow (eating) or the tongue sprite
local TONGUE = { 204, 102, 119 }
local TONGUE_SHADE = { 182, 90, 112 }
local KEY_COLOURS = {                 -- palette-shader keys mark the frog body frames
  [255 * 65536] = true, [255 * 256] = true, [255] = true,
  [255 * 256 + 255] = true, [255 * 65536 + 255 * 256] = true, [255 * 65536 + 255] = true,
}

local function px255(img, x, y)
  local r, g, b, a = img:getPixel(x, y)
  return math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), a
end

local function same(r, g, b, c) return r == c[1] and g == c[2] and b == c[3] end

-- finds every eye / sclera / underbelly / overalls pixel in the player sprites,
-- recording what part it is in each world plus its original colours
local function buildEyeMask()
  local tex = game.g.spritesheet_texture and game.g.spritesheet_texture.image
  if not tex or not game.g.spritesheet_dream then return {} end
  local dream = love.graphics.readbackTexture(game.g.spritesheet_dream)
  local awake = love.graphics.readbackTexture(game.g.spritesheet_awake)
  sheet_data = { awake = awake, dream = dream }
  local seen, mask = {}, {}
  for name, spr in pairs(tn.internals.sprites) do
    if type(name) == 'string' and name:find('player') and spr.texture == tex and spr.frames then
      for _, q in ipairs(spr.frames) do
        local ok, x, y, w, h = pcall(function() return q:getViewport() end)
        if ok and x then
          -- is this a frog body frame, does it show the tongue, where are its eyes?
          local frog, eyes = false, {}
          local tongue_frame = name == 'sp_player_tongue'
          for yy = y, y + h - 1 do
            for xx = x, x + w - 1 do
              local ar, ag, ab, aa = px255(awake, xx, yy)
              if aa > 0.99 and KEY_COLOURS[ar * 65536 + ag * 256 + ab] then frog = true end
              if aa > 0.99 and same(ar, ag, ab, TONGUE_SHADE) then tongue_frame = true end
              local dr, dg, db, da = px255(dream, xx, yy)
              if da > 0.99 and same(dr, dg, db, EYE_DREAM) then eyes[xx * 4096 + yy] = true end
            end
          end
          local function nearEye(xx, yy)
            for dx = -1, 1 do
              for dy = -1, 1 do
                if eyes[(xx + dx) * 4096 + yy + dy] then return true end
              end
            end
            return false
          end
          local function isKey(xx, yy)
            if xx < x or yy < y or xx >= x + w or yy >= y + h then return false end
            local r, g, b, a = px255(awake, xx, yy)
            return a > 0.99 and KEY_COLOURS[r * 65536 + g * 256 + b] == true
          end
          -- the outer edge borders transparency or the white sticker outline
          local function onEdge(xx, yy)
            for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
              local nx, ny = xx + d[1], yy + d[2]
              if nx < x or ny < y or nx >= x + w or ny >= y + h then return true end
              local r, g, b, a = px255(awake, nx, ny)
              if a < 0.99 or (r >= 254 and g >= 254 and b >= 254) then return true end
            end
            return false
          end
          -- mouth: outline-coloured, inside the face, with skin directly above, and
          -- at least two pixels wide (single pixels like that are arm outlines)
          local function mouthCandidate(xx, yy)
            local r, g, bb, a = px255(awake, xx, yy)
            return a > 0.99 and same(r, g, bb, OUTLINE.awake)
              and isKey(xx, yy - 1) and not nearEye(xx, yy) and not onEdge(xx, yy)
          end
          local function isMouth(xx, yy)
            return mouthCandidate(xx, yy) and (mouthCandidate(xx - 1, yy) or mouthCandidate(xx + 1, yy))
          end
          for yy = y, y + h - 1 do
            for xx = x, x + w - 1 do
              local key = xx * 4096 + yy
              if not seen[key] then
                local ar, ag, ab, aa = px255(awake, xx, yy)
                local dr, dg, db, da = px255(dream, xx, yy)
                local ca, cd = nil, nil
                local function isTongue(r, g, b, a)
                  return tongue_frame and a > 0.99 and (same(r, g, b, TONGUE) or same(r, g, b, TONGUE_SHADE))
                end
                if eyes[key] then ca = 'eyes' cd = 'deyes'
                elseif isTongue(ar, ag, ab, aa) or isTongue(dr, dg, db, da) then
                  if isTongue(ar, ag, ab, aa) then ca = 'tongue' end
                  if isTongue(dr, dg, db, da) then cd = 'tongue' end
                elseif frog then
                  if aa > 0.99 then
                    if same(ar, ag, ab, OUTLINE.awake) and isMouth(xx, yy) then ca = 'mouth'
                    elseif same(ar, ag, ab, LIGHT) and nearEye(xx, yy) then ca = 'sclera'
                    elseif same(ar, ag, ab, LIGHT) or same(ar, ag, ab, SHADOW) then ca = 'belly'
                    elseif OVERALLS[ar * 65536 + ag * 256 + ab] then ca = 'overalls' end
                  end
                  if da > 0.99 then
                    if same(dr, dg, db, OUTLINE.dream) and isMouth(xx, yy) then cd = 'mouth'
                    elseif same(dr, dg, db, LIGHT) or same(dr, dg, db, SHADOW) then cd = 'belly'
                    elseif OVERALLS[dr * 65536 + dg * 256 + db] then cd = 'overalls' end
                  end
                end
                if ca or cd then
                  seen[key] = true
                  table.insert(mask, {
                    x = xx, y = yy,
                    awake = { ar, ag, ab, aa }, dream = { dr, dg, db, da },
                    part = { awake = ca, dream = cd },
                  })
                end
              end
            end
          end
        end
      end
    end
  end
  -- smallest rectangle holding every painted pixel, so live updates only upload that
  if #mask > 0 then
    local x1, y1, x2, y2 = math.huge, math.huge, -1, -1
    for _, p in ipairs(mask) do
      if p.x < x1 then x1 = p.x end
      if p.y < y1 then y1 = p.y end
      if p.x > x2 then x2 = p.x end
      if p.y > y2 then y2 = p.y end
    end
    mask_box = { x = x1, y = y1, w = x2 - x1 + 1, h = y2 - y1 + 1 }
  end
  return mask
end

local function lightness(c)
  return (math.max(c[1], c[2], c[3]) + math.min(c[1], c[2], c[3])) / 510
end

-- colour for one pixel: flat for eyes/sclera, shaded from the pick for the rest
local function partColour(part, orig, pick)
  local ref = SHADE_REF[part]
  if not ref then return pick end
  local h, s, l = rgbToHsl(pick[1] / 255, pick[2] / 255, pick[3] / 255)
  local nl = clamp(l * lightness(orig) / lightness(ref), 0.02, 0.98)
  local r, g, b = hslToRgb(h, s, nl)
  return { r * 255, g * 255, b * 255 }
end

local function anyCustom()
  for _ in pairs(custom) do return true end
  return false
end

-- must be called outside of drawing (step / input / start events)
local function paintEyes()
  if not eye_mask then eye_mask = buildEyeMask() end
  if #eye_mask == 0 or not sheet_data or not mask_box then return end
  if not anyCustom() and not painted then return end
  love.graphics.push('all')
  love.graphics.origin()
  love.graphics.setShader()
  love.graphics.setBlendMode('replace', 'premultiplied')
  love.graphics.setPointSize(1)
  love.graphics.setColor(1, 1, 1, 1)
  for _, world in ipairs({ 'awake', 'dream' }) do
    local data = sheet_data[world]
    local pts = {}
    for _, p in ipairs(eye_mask) do
      local orig = p[world]
      local part = p.part[world]
      local c = orig
      if part and custom[part] and orig[4] > 0.99 then
        c = partColour(part, orig, custom[part])
      end
      local r, g, b = c[1] / 255, c[2] / 255, c[3] / 255
      table.insert(pts, { p.x + 0.5, p.y + 0.5, r, g, b, orig[4] })
      data:setPixel(p.x, p.y, r, g, b, orig[4])
    end
    -- the canvases are what the game copies from when you swap worlds
    love.graphics.setCanvas(game.g['spritesheet_' .. world])
    love.graphics.points(pts)
    love.graphics.setCanvas()
  end
  love.graphics.pop()
  -- update the live texture: only the small area the player sprites use
  local world = game.g.world == 'dream' and 'dream' or 'awake'
  local box = mask_box
  if not region then region = love.image.newImageData(box.w, box.h) end
  region:paste(sheet_data[world], 0, 0, box.x, box.y, box.w, box.h)
  game.g.spritesheet_texture.image:replacePixels(region, nil, nil, box.x, box.y)
  painted = anyCustom()
end

local function dataName()
  return 'colour_picker_slot' .. tostring((game.g.settings and game.g.settings.file) or '1') .. '.json'
end

local function saveEyes()
  mod.save({ colours = custom }, dataName())
end

local function loadEyes()
  local data = mod.load(dataName())
  custom = {}
  if type(data) ~= 'table' then return end
  local function col(c)
    if type(c) == 'table' and #c >= 3 then return { c[1], c[2], c[3] } end
    return nil
  end
  if type(data.colours) == 'table' then
    for part in pairs(PAINTED) do custom[part] = col(data.colours[part]) end
  end
  -- older saves
  custom.eyes = custom.eyes or col(data.eyes_awake) or col(data.eyes)
  custom.deyes = custom.deyes or col(data.eyes_dream) or col(data.eyes)
end

----------------------------------------------------------------------------
-- UI
----------------------------------------------------------------------------

local function inside(mx, my, x, y, w, h)
  return mx >= x and mx < x + w and my >= y and my < y + h
end

local function layout()
  px = math.floor((game.g.game_width - PW) / 2)
  py = math.floor((game.g.game_height - PH) / 2)
end

local TAB_W = { 34, 34, 58, 50, 42, 34, 62, 42, 38 }
local TAB_ROW = { 1, 1, 1, 1, 1, 2, 2, 2, 2 }
local function tabRect(i)
  local x = px + 8
  for j = 1, i - 1 do
    if TAB_ROW[j] == TAB_ROW[i] then x = x + TAB_W[j] + 4 end
  end
  return x, py + 16 + (TAB_ROW[i] - 1) * 14, TAB_W[i], 12
end
local function resetRect() return px + PW - 100, py + PH - 18, 44, 12 end
local function doneRect() return px + PW - 52, py + PH - 18, 44, 12 end

local function buildHueImg()
  local data = love.image.newImageData(1, HUE.h)
  for y = 0, HUE.h - 1 do
    local r, g, b = hsvToRgb(y / HUE.h, 1, 1)
    data:setPixel(0, y, r, g, b, 1)
  end
  hue_img = love.graphics.newImage(data)
  hue_img:setFilter('nearest', 'nearest')
end

local function buildSvImg(h)
  local data = love.image.newImageData(SV.w, SV.h)
  for y = 0, SV.h - 1 do
    for x = 0, SV.w - 1 do
      local r, g, b = hsvToRgb(h, x / (SV.w - 1), 1 - y / (SV.h - 1))
      data:setPixel(x, y, r, g, b, 1)
    end
  end
  sv_img = love.graphics.newImage(data)
  sv_img:setFilter('nearest', 'nearest')
  sv_hue = h
end

local function currentRgb255()
  local c = hsv[target]
  local r, g, b = hsvToRgb(c[1], c[2], c[3])
  return to255(r, g, b)
end

local function applyCurrent()
  if target == 'skin' then applySkin()
  elseif target == 'blush' then applyBlush()
  else
    local c = currentRgb255()
    custom[target] = { c[1], c[2], c[3] }
    live_dirty = true
    eyes_dirty = true
  end
end

local function updateDrag()
  local mx, my = game.g.mouse.x, game.g.mouse.y
  local c = hsv[target]
  if drag == 'sv' then
    c[2] = clamp((mx - (px + SV.x)) / (SV.w - 1), 0, 1)
    c[3] = clamp(1 - (my - (py + SV.y)) / (SV.h - 1), 0, 1)
    applyCurrent()
  elseif drag == 'hue' then
    c[1] = clamp((my - (py + HUE.y)) / HUE.h, 0, 0.999)
    applyCurrent()
  end
end

local function resetTarget()
  local def = game.g.colors.player
  local pal = game.g.player.props.palette
  if target == 'skin' then
    local new = { copyCol(def[1]), copyCol(def[2]), copyCol(def[3]), copyCol(def[4]), copyCol(def[5]), copyCol(pal[6]) }
    game.g.player.props.palette = new
    sendPalette(new)
  elseif target == 'blush' then
    local new = {}
    for i = 1, 5 do new[i] = copyCol(pal[i]) end
    new[6] = copyCol(def[6])
    game.g.player.props.palette = new
    sendPalette(new)
  else
    custom[target] = nil
    paintEyes()
    saveEyes()
  end
  syncFromPalette()
end

local function drawPanel()
  layout()
  local mx, my = game.g.mouse.x, game.g.mouse.y
  local white = game.g.colors.font_white
  local grey = game.g.colors.font_lbgrey

  love.graphics.setColor(0, 0, 0, 0.45)
  love.graphics.rectangle('fill', 0, 0, game.g.game_width, game.g.game_height)
  love.graphics.setColor(1, 1, 1, 1)
  tn.draw.slice('sp_tooltip', 2, px, py, PW, PH)
  tn.draw.text('Frog colours', px + 8, py + 4, white)

  -- tabs
  for i, t in ipairs(TARGETS) do
    local x, y, w, h = tabRect(i)
    local a = 0.08
    if t == target then a = 0.28 elseif inside(mx, my, x, y, w, h) then a = 0.16 end
    love.graphics.setColor(1, 1, 1, a)
    love.graphics.rectangle('fill', x, y, w, h)
    love.graphics.setColor(1, 1, 1, 1)
    tn.draw.text(LABELS[t], x, y + 1, white, nil, w, 'center')
  end

  -- sv square + hue bar
  local c = hsv[target]
  if not hue_img then buildHueImg() end
  if not sv_img or sv_hue ~= c[1] then buildSvImg(c[1]) end
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(sv_img, px + SV.x, py + SV.y)
  love.graphics.draw(hue_img, px + HUE.x, py + HUE.y, 0, HUE.w, 1)

  -- markers
  local sx = px + SV.x + math.floor(c[2] * (SV.w - 1))
  local sy = py + SV.y + math.floor((1 - c[3]) * (SV.h - 1))
  love.graphics.setColor(0, 0, 0, 1)
  love.graphics.rectangle('line', sx - 2.5, sy - 2.5, 5, 5)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle('line', sx - 1.5, sy - 1.5, 3, 3)
  local hy = py + HUE.y + math.floor(c[1] * HUE.h)
  love.graphics.setColor(0, 0, 0, 1)
  love.graphics.rectangle('line', px + HUE.x - 1.5, hy - 1.5, HUE.w + 3, 3)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.rectangle('line', px + HUE.x - 0.5, hy - 0.5, HUE.w + 1, 1)

  -- swatch + hex
  local cur = currentRgb255()
  love.graphics.setColor(cur[1] / 255, cur[2] / 255, cur[3] / 255, 1)
  love.graphics.rectangle('fill', px + SV.x, py + SV.y + SV.h + 6, 12, 10)
  love.graphics.setColor(1, 1, 1, 1)
  local label = hex(cur)
  if PAINTED[target] and custom[target] == nil then label = 'default' end
  tn.draw.text(label, px + SV.x + 16, py + SV.y + SV.h + 7, grey)

  -- skin shade strip
  if target == 'skin' then
    local pal = game.g.player.props.palette
    for i = 1, 3 do
      local p = pal[i]
      love.graphics.setColor(p[1] / 255, p[2] / 255, p[3] / 255, 1)
      love.graphics.rectangle('fill', px + SV.x + 56 + (i - 1) * 8, py + SV.y + SV.h + 6, 8, 10)
    end
    love.graphics.setColor(1, 1, 1, 1)
  end

  -- frog preview (uses the real player sprite + palette shader)
  sendPalette(game.g.player.props.palette)
  love.graphics.setShader(game.g.shader_player)
  local frame = math.floor(love.timer.getTime() * 4) % 4 + 1
  tn.draw.sprite('sp_player_idle', frame, px + 132, py + 48, 0, 4, 4)
  love.graphics.setShader()
  if PAINTED[target] then
    local msg = nil
    local only = ONLY_WORLD[target]
    if only and only ~= (game.g.world == 'dream' and 'dream' or 'awake') then
      msg = target == 'sclera' and '(awake frog only)' or '(shows in the other world)'
    end
    tn.draw.text(msg, px + 104, py + PH - 32, grey, nil, PW - 112, 'center')
  end

  -- buttons
  local x, y, w, h = resetRect()
  love.graphics.setColor(1, 1, 1, inside(mx, my, x, y, w, h) and 0.2 or 0.1)
  love.graphics.rectangle('fill', x, y, w, h)
  love.graphics.setColor(1, 1, 1, 1)
  tn.draw.text('Reset', x, y + 1, white, nil, w, 'center')
  x, y, w, h = doneRect()
  love.graphics.setColor(1, 1, 1, inside(mx, my, x, y, w, h) and 0.2 or 0.1)
  love.graphics.rectangle('fill', x, y, w, h)
  love.graphics.setColor(1, 1, 1, 1)
  tn.draw.text('Done', x, y + 1, white, nil, w, 'center')
  love.graphics.setColor(1, 1, 1, 1)
end

local function closePanel()
  open = false
  drag = nil
  if eyes_dirty then
    eyes_dirty = false
    saveEyes()
  end
end

local function patchEvents()
  local orig_key = game.event.key
  game.event.key = function(k, s, r)
    if k == cfg.open_key and game.g.game_state == 'GAME' and (game.g.console or '') == '' and game.g.player then
      if open then closePanel() else
        open = true
        syncFromPalette()
      end
      return nil
    end
    if open then
      if k == 'escape' then closePanel() end
      return nil
    end
    return orig_key(k, s, r)
  end

  local orig_mouse = game.event.mouse
  game.event.mouse = function(mtype, x, y, btn, ...)
    if not open then return orig_mouse(mtype, x, y, btn, ...) end
    -- the engine clicks highlighted UI right after this event; stop that
    tn.highlighted.ui = nil
    tn.highlighted.menu = nil
    tn.highlighted.obj = nil
    layout()
    if mtype == 'pressed' and btn == 1 then
      local mx, my = game.g.mouse.x, game.g.mouse.y
      for i, t in ipairs(TARGETS) do
        if inside(mx, my, tabRect(i)) then
          target = t
          drag = nil
          return nil
        end
      end
      if inside(mx, my, px + SV.x, py + SV.y, SV.w, SV.h) then
        drag = 'sv'; updateDrag()
      elseif inside(mx, my, px + HUE.x - 2, py + HUE.y, HUE.w + 4, HUE.h) then
        drag = 'hue'; updateDrag()
      elseif inside(mx, my, resetRect()) then
        resetTarget()
      elseif inside(mx, my, doneRect()) then
        closePanel()
      end
    elseif mtype == 'released' and btn == 1 then
      drag = nil
    end
    return nil
  end

  -- freeze movement etc. while the picker is open
  local orig_held = tn.class.input.held
  tn.class.input.held = function(self, key)
    if open and self == game.g.input then return false end
    return orig_held(self, key)
  end

  -- a brand new world in this slot starts with default eyes
  local orig_resetGame = game.world.resetGame
  game.world.resetGame = function(clear_foliage, ...)
    if clear_foliage == true then fresh_world = true end
    return orig_resetGame(clear_foliage, ...)
  end
end

----------------------------------------------------------------------------
-- mod events
----------------------------------------------------------------------------

M.load = function(id)
  local raw = mod.read(id, 'settings.json')
  if raw then
    local ok, data = pcall(tn.internals.json.decode, raw)
    if ok and type(data) == 'table' and type(data.open_key) == 'string' then
      cfg.open_key = data.open_key:lower()
    end
  end
  mudcowSettings(id, 'Mudcow Dream Appearance', cfg, {
    { key = 'open_key', label = 'Open picker key', type = 'key' },
  })
  patchEvents()
  return true
end

M.start = function()
  if fresh_world then
    fresh_world = false
    custom = {}
    saveEyes()
  else
    loadEyes()
  end
  paintEyes()
  syncFromPalette()
end

M.step = function(dt)
  -- repaint live at most once per frame while picking
  if live_dirty then
    live_dirty = false
    paintEyes()
  end
  if not open then return end
  if drag then
    if love.mouse.isDown(1) then
      updateDrag()
    else
      drag = nil
    end
  end
  if not drag and eyes_dirty then
    eyes_dirty = false
    saveEyes()
  end
end

M.save = function()
  saveEyes()
end

M.draw = function(kind)
  if kind == 'ui' and open and game.g.player then
    love.graphics.push('all')
    love.graphics.setShader()
    drawPanel()
    love.graphics.pop()
  end
end

return M
