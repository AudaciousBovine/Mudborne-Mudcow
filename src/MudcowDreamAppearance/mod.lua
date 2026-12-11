-- Mudcow Dream Appearance
-- Pick your frog's colours from a full colour picker. Open it from any bed's
-- "Dream Appearance" button (under Commune).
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

local TARGETS = { 'overalls', 'skin', 'belly', 'blush', 'sclera', 'eyes', 'deyes', 'mouth', 'tongue' }
local LABELS = {
  skin = 'Skin', blush = 'Blush', belly = 'Underbelly', overalls = 'Overalls',
  eyes = 'Eyes', deyes = 'Dream Eyes', sclera = 'Sclera', mouth = 'Mouth', tongue = 'Tongue',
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

-- menu layout (all positions are inside the menu)
local MENU_W, MENU_H = 316, 189   -- footer: 1px above, between and below the preset rows
local ROW_X, ROW_Y, ROW_STEP = 9, 20, 15             -- part buttons down the left
local BTN_W, BTN_H = 62, 13                          -- 9-slice sp_button, drawn at this size
local SW_X, SW_STEP = 74, 13                         -- swatches beside each button
local SV = { x = 126, y = 36, w = 72, h = 72 }       -- saturation/value square
local HUE = { x = 208, y = 36, w = 8, h = 72 }       -- hue bar
local FROG_X, FROG_Y = 222, 24                       -- preview frog (4x)
local HEX_X, HEX_Y = 145, 116                        -- hex text box (sp_button_name, 140x16)
local note_text, note_text2, note_until = '', nil, 0   -- short message under the hex box
local picker = nil                                   -- the game menu (built on demand)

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
  live_dirty = true          -- the tongue sprite's skin pixel carries the colour itself
end

local function applyBlush()
  local r, g, b = hsvToRgb(hsv.blush[1], hsv.blush[2], hsv.blush[3])
  local pal = game.g.player.props.palette
  local new = {}
  for i = 1, 5 do new[i] = copyCol(pal[i]) end
  new[6] = to255(r, g, b)
  game.g.player.props.palette = new
  sendPalette(new)
  live_dirty = true          -- the tongue sprite's cheek pixel carries the blush itself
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
-- the same shades as colours, lightest first (the menu shows 1, 2 and 4)
local OVERALLS_SHADES = { { 125, 96, 110 }, { 99, 80, 99 }, { 79, 67, 86 }, { 69, 56, 77 }, { 59, 50, 69 } }
local OUTLINE = { awake = { 32, 48, 54 }, dream = { 39, 31, 69 } }
-- tongue + its shadow; the light pink is also hand-drawn on the cheering cheeks,
-- so it only counts in frames that also have the shadow (eating) or the tongue sprite
local TONGUE = { 204, 102, 119 }
local TONGUE_SHADE = { 182, 90, 112 }
local BLUSH_KEY = { 255, 0, 255 }     -- the palette shader's blush key
-- the tongue sprite's hand-painted dark skin pixel (it's drawn without the shader)
local TONGUE_SKIN = { awake = { 45, 77, 75 }, dream = { 60, 50, 99 } }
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
                -- tongue pixels touch other tongue pixels; a lone pink pixel of the
                -- same colour is a hand-painted cheek (the tongue sprite has one,
                -- the cheering frames have them), which should follow Blush instead
                local function pinkAt(sheet, nx, ny)
                  if nx < x or ny < y or nx >= x + w or ny >= y + h then return false end
                  local r, g, b, a = px255(sheet, nx, ny)
                  return a > 0.99 and (same(r, g, b, TONGUE) or same(r, g, b, TONGUE_SHADE))
                end
                local function pinkPart(sheet, r, g, b, a)
                  if a < 0.99 then return nil end
                  local shade = same(r, g, b, TONGUE_SHADE)
                  if not shade and not same(r, g, b, TONGUE) then return nil end
                  if tongue_frame and (pinkAt(sheet, xx - 1, yy) or pinkAt(sheet, xx + 1, yy)
                    or pinkAt(sheet, xx, yy - 1) or pinkAt(sheet, xx, yy + 1)) then
                    return 'tongue'
                  end
                  if shade then return nil end
                  -- body frames go through the palette shader, the tongue sprite doesn't
                  if frog then return 'cheek' end
                  if name == 'sp_player_tongue' then return 'cheek_raw' end
                  return nil
                end
                local pa = pinkPart(awake, ar, ag, ab, aa)
                local pd = pinkPart(dream, dr, dg, db, da)
                if name == 'sp_player_tongue' then
                  if aa > 0.99 and same(ar, ag, ab, TONGUE_SKIN.awake) then pa = 'skin_raw' end
                  if da > 0.99 and same(dr, dg, db, TONGUE_SKIN.dream) then pd = 'skin_raw' end
                end
                if eyes[key] then ca = 'eyes' cd = 'deyes'
                elseif pa or pd then
                  ca, cd = pa, pd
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
      if part == 'cheek' then
        c = BLUSH_KEY                          -- the shader turns this into your blush
      elseif part == 'cheek_raw' then
        c = game.g.player.props.palette[6]     -- drawn without the shader: use blush itself
      elseif part == 'skin_raw' then
        c = game.g.player.props.palette[3]     -- same, with the dark skin shade
      elseif part and custom[part] and orig[4] > 0.99 then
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
  if not picker then return end
  -- mouse position inside the menu
  local mx, my = tn.mouse.rx - picker.x, tn.mouse.ry - picker.y
  local c = hsv[target]
  if drag == 'sv' then
    c[2] = clamp((mx - SV.x) / (SV.w - 1), 0, 1)
    c[3] = clamp(1 - (my - SV.y) / (SV.h - 1), 0, 1)
    applyCurrent()
  elseif drag == 'hue' then
    c[1] = clamp((my - HUE.y) / HUE.h, 0, 0.999)
    applyCurrent()
  end
end

-- what the frog looked like when the picker opened (Revert goes back to it)
local snapshot = nil

local function copyPalette(pal)
  local out = {}
  for i = 1, 6 do out[i] = copyCol(pal[i]) end
  return out
end

local function copyCustom(src)
  local out = {}
  for k, v in pairs(src) do out[k] = { v[1], v[2], v[3] } end
  return out
end

local function takeSnapshot()
  snapshot = { palette = copyPalette(game.g.player.props.palette), custom = copyCustom(custom) }
end

-- set the whole look at once: skin + blush palette and every painted part
local function setLook(palette, parts)
  game.g.player.props.palette = copyPalette(palette)
  sendPalette(game.g.player.props.palette)
  custom = copyCustom(parts)
  paintEyes()
  saveEyes()
  eyes_dirty = false
  syncFromPalette()
end

local function revertLook()
  if snapshot then setLook(snapshot.palette, snapshot.custom) end
end

-- the New Game screen's 8 colour presets, in its order and with its letters
local PRESETS = {
  { 'player', 'M' }, { 'mushroom1', 'A' }, { 'mushroom5', 'N' }, { 'mushroom2', 'O' },
  { 'mushroom3', 'U' }, { 'mushroom12', 'R' }, { 'mushroom8', 'E' }, { 'mushroom4', 'S' },
}

-- a preset is the game's look from scratch: its skin + blush, every other part default
local function applyPreset(name)
  local pal = game.g.colors[name]
  if pal then setLook(pal, {}) end
end

local function isPreset(name)
  local pal, cur = game.g.colors[name], game.g.player.props.palette
  if not pal or next(custom) then return false end
  for _, i in ipairs({ 1, 2, 3, 6 }) do
    local a, b = pal[i], cur[i]
    if math.floor(a[1] + 0.5) ~= math.floor(b[1] + 0.5) or math.floor(a[2] + 0.5) ~= math.floor(b[2] + 0.5)
      or math.floor(a[3] + 0.5) ~= math.floor(b[3] + 0.5) then
      return false
    end
  end
  return true
end

----------------------------------------------------------------------------
-- the picker menu (a real game menu, built from the game's own sprites)
----------------------------------------------------------------------------

-- the colour a part's button stands for
local function partRgb(part)
  if part == 'skin' or part == 'blush' then
    local c = hsv[part]
    local r, g, b = hsvToRgb(c[1], c[2], c[3])
    return to255(r, g, b)
  end
  return custom[part] or DEFAULT_RGB[part]
end

-- the game's own shades each swatch row shows (shaded parts follow your pick)
local SWATCH_SHADES = {
  belly = { LIGHT, SHADOW },
  overalls = { OVERALLS_SHADES[1], OVERALLS_SHADES[2], OVERALLS_SHADES[4] },
  tongue = { TONGUE, TONGUE_SHADE },
}
local function swatches(part)
  if part == 'skin' then
    local pal = game.g.player.props.palette
    return { pal[1], pal[2], pal[3] }
  end
  local shades = SWATCH_SHADES[part]
  if not shades then return { partRgb(part) } end
  local out = {}
  for i, orig in ipairs(shades) do
    out[i] = custom[part] and partColour(part, orig, custom[part]) or orig
  end
  return out
end

-- draw plain colours/gradients without whatever shader the game has active
local function plain(fn)
  local prev = love.graphics.getShader()
  love.graphics.setShader()
  fn()
  love.graphics.setShader(prev)
  love.graphics.setColor(1, 1, 1, 1)
end

local function fill(c, x, y, w, h)
  love.graphics.setColor(c[1] / 255, c[2] / 255, c[3] / 255, 1)
  love.graphics.rectangle('fill', x, y, w, h)
end

----------------------------------------------------------------------------
-- hex text box
----------------------------------------------------------------------------

local editing = false
local edit_buf = ''
local edit_fresh = false    -- box still shows the old code; the first key replaces it
local hex_ui = nil

local function startEdit()
  editing = true
  edit_buf = hex(currentRgb255()):sub(2)
  edit_fresh = true
  love.keyboard.setTextInput(true)
end

local function finishEdit(apply)
  if not editing then return end
  editing = false
  love.keyboard.setTextInput(false)
  local b = edit_buf
  if #b == 3 then b = b:sub(1, 1):rep(2) .. b:sub(2, 2):rep(2) .. b:sub(3, 3):rep(2) end
  if apply and #b == 6 then
    local r, g, bl = tonumber(b:sub(1, 2), 16), tonumber(b:sub(3, 4), 16), tonumber(b:sub(5, 6), 16)
    hsv[target] = { rgbToHsv(r / 255, g / 255, bl / 255) }
    applyCurrent()
    if eyes_dirty then eyes_dirty = false; saveEyes() end
  end
end

local function closePanel()
  finishEdit(true)
  open = false
  drag = nil
  if eyes_dirty then
    eyes_dirty = false
    saveEyes()
  end
end

----------------------------------------------------------------------------
-- the picker menu (a real game menu, built from the game's own sprites)
----------------------------------------------------------------------------

local function menuDraw(menu, mx, my, bg)
  local white = game.g.colors.font_white
  local grey = game.g.colors.font_lbgrey
  if bg == true then
    -- part list + picker area, like the bed's inset panels
    tn.draw.slice('sp_menu_bg', 1, mx + 6, my + 16, 106, 137)
    tn.draw.slice('sp_menu_bg', 1, mx + 120, my + 16, MENU_W - 130, 137)
    -- dark frames behind the square and the hue bar
    tn.draw.slice('sp_menu_bg', 3, mx + SV.x - 2, my + SV.y - 2, SV.w, SV.h)
    tn.draw.slice('sp_menu_bg', 3, mx + HUE.x - 2, my + HUE.y - 2, HUE.w, HUE.h)
    tn.draw.text(LABELS[target], mx + SV.x - 2, my + 20, white, nil, SV.w + 4, 'center')
    return
  end

  -- title bar, same as object menus
  local labelcol = 'label_wood'
  if tn.highlighted.menu == menu.id then labelcol = 'label_wood_light' end
  if tn.dragging.menu == menu.id then labelcol = 'outline' end
  tn.draw.text(menu.label, mx, my + 5, game.g.colors[labelcol], game.g.font_sym, menu.w + 1, 'center')
  tn.draw.sprite('sp_menu_decal1', 1, mx + 5, my + 5)
  tn.draw.sprite('sp_menu_decal1', 2, mx + menu.w - 8, my + 5)

  -- frog preview (the real player sprites + palette shader); tongue plays the eat
  local prev = love.graphics.getShader()
  sendPalette(game.g.player.props.palette)
  love.graphics.setShader(game.g.shader_player)
  local t = love.timer.getTime()
  if target == 'tongue' and t % 1 < 0.5 then
    tn.draw.sprite('sp_player_nom', 1, mx + FROG_X, my + FROG_Y, 0, 4, 4)
    tn.draw.sprite('sp_player_tongue', 1, mx + FROG_X + 13 * 4, my + FROG_Y + 10 * 4, 0, 4, 4)
  else
    tn.draw.sprite('sp_player_idle', math.floor(t * 4) % 4 + 1, mx + FROG_X, my + FROG_Y, 0, 4, 4)
  end
  love.graphics.setShader(prev)

  -- notes for parts the current frog doesn't show
  local only = ONLY_WORLD[target]
  local noting = note_until > love.timer.getTime()
  if not noting and only and only ~= (game.g.world == 'dream' and 'dream' or 'awake') then
    local msg = target == 'sclera' and '(awake frog only)' or '(shows in the other world)'
    tn.draw.text(msg, mx + 120, my + 144, grey, nil, MENU_W - 126, 'center')
  end
  if noting then
    tn.draw.text(note_text, mx + 120, my + 132, grey, nil, MENU_W - 126, 'center')
    if note_text2 then tn.draw.text(note_text2, mx + 120, my + 144, grey, nil, MENU_W - 126, 'center') end
  end
end

-- a part button (teal when selected, like the game's active buttons) + its swatches
local function partDraw(ui, sx, sy)
  local frame = ui.props.part == target and 1 or 4
  if tn.highlighted.ui == ui.id then frame = frame + 1 end
  tn.draw.slice('sp_button', frame, sx, sy, BTN_W - 6, BTN_H - 6)
  tn.draw.text(LABELS[ui.props.part], sx + 1, sy, game.g.colors.font_white, nil, BTN_W, 'center')
  local cols = swatches(ui.props.part)
  for j, c in ipairs(cols) do
    local x = sx - ROW_X + SW_X + (j - 1) * SW_STEP
    tn.draw.sprite('sp_button_color', 1, x, sy)
    plain(function() fill(c, x + 2, sy + 2, 9, 9) end)
  end
end

local function svDraw(ui, sx, sy)
  local c = hsv[target]
  if not sv_img or sv_hue ~= c[1] then buildSvImg(c[1]) end
  plain(function() love.graphics.draw(sv_img, sx, sy) end)
  -- selector: the cauldron's peg
  local px = sx + math.floor(c[2] * (SV.w - 1))
  local py = sy + math.floor((1 - c[3]) * (SV.h - 1))
  local lit = tn.highlighted.ui == ui.id or drag == 'sv'
  tn.draw.sprite('sp_mechanism2', lit and 2 or 1, px - 5, py - 5)
end

local function hueDraw(ui, sx, sy)
  if not hue_img then buildHueImg() end
  plain(function() love.graphics.draw(hue_img, sx, sy, 0, HUE.w, 1) end)
  -- the crusher's handle, crossing the bar at the picked hue
  local hy = sy + math.floor(hsv[target][1] * HUE.h)
  local lit = tn.highlighted.ui == ui.id or drag == 'hue'
  tn.draw.sprite('sp_mechanism1', lit and 2 or 1, sx + math.floor(HUE.w / 2) - 7, hy - 4)
end

local function hexDraw(ui, sx, sy)
  local lit = editing or tn.highlighted.ui == ui.id
  tn.draw.sprite('sp_button_name', lit and 2 or 1, sx, sy)
  local text
  if editing then
    local cursor = (love.timer.getTime() % 1 < 0.5) and '_' or ' '
    text = '#' .. edit_buf .. cursor
  else
    text = hex(currentRgb255())
    if PAINTED[target] and custom[target] == nil then text = 'default' end
  end
  tn.draw.text(text, sx + 1, sy + 1, game.g.colors.font_white, nil, 140, 'center')
end

----------------------------------------------------------------------------
-- your own presets: 8 shared slots holding a whole look
----------------------------------------------------------------------------

local MY_PRESETS_FILE = 'dream_presets.json'
local my_presets = nil       -- [1..8] = { palette = {6 colours}, custom = {...} } or false
local selected_slot = nil   -- the slot you clicked (Save uses it only if it's empty)

local function showNote(text, text2)
  note_text = text
  note_text2 = text2
  note_until = love.timer.getTime() + 3
end

local function loadMyPresets()
  my_presets = {}
  local data = mod.load(MY_PRESETS_FILE)
  local slots = type(data) == 'table' and type(data.slots) == 'table' and data.slots or {}
  for i = 1, 8 do
    local sl = slots[i]
    if type(sl) == 'table' and type(sl.palette) == 'table' and #sl.palette == 6 then
      local parts = {}
      if type(sl.custom) == 'table' then
        for part in pairs(PAINTED) do
          local c = sl.custom[part]
          if type(c) == 'table' and #c >= 3 then parts[part] = { c[1], c[2], c[3] } end
        end
      end
      my_presets[i] = { palette = copyPalette(sl.palette), custom = parts }
    else
      my_presets[i] = false
    end
  end
end

local function saveMyPresets()
  local slots = {}
  for i = 1, 8 do slots[i] = my_presets[i] or { empty = true } end
  mod.save({ slots = slots }, MY_PRESETS_FILE)
end

local function saveCurrentLook()
  if not my_presets then loadMyPresets() end
  -- new looks only ever go into empty slots: a selected empty slot, else the first empty
  local slot = selected_slot
  if slot and my_presets[slot] then slot = nil end
  if not slot then
    for i = 1, 8 do
      if not my_presets[i] then slot = i; break end
    end
  end
  if not slot then
    showNote('No empty preset slots', 'Right click one to clear it')
    return false
  end
  my_presets[slot] = { palette = copyPalette(game.g.player.props.palette), custom = copyCustom(custom) }
  saveMyPresets()
  return true
end

local function round(v) return math.floor(v + 0.5) end
local function sameCol(a, b)
  return a and b and round(a[1]) == round(b[1]) and round(a[2]) == round(b[2]) and round(a[3]) == round(b[3])
end

-- is this saved look the one the frog has right now?
local function isMyPreset(sl)
  local cur = game.g.player.props.palette
  for _, i in ipairs({ 1, 2, 3, 6 }) do
    if not sameCol(sl.palette[i], cur[i]) then return false end
  end
  for part in pairs(PAINTED) do
    local a, b = sl.custom[part], custom[part]
    if (a == nil) ~= (b == nil) or (a and not sameCol(a, b)) then return false end
  end
  return true
end

-- every preset sits in the dark slot, with its colour as a smaller square inside
local function presetSlot(sx, sy, lit, col)
  tn.draw.sprite('sp_button_color', lit and 2 or 1, sx, sy)
  if col then plain(function() fill(col, sx + 2, sy + 2, 9, 9) end) end
end

local function myPresetDraw(ui, sx, sy)
  if not my_presets then loadMyPresets() end
  local sl = my_presets[ui.props.slot]
  local lit = tn.highlighted.ui == ui.id or selected_slot == ui.props.slot
  presetSlot(sx, sy, lit, sl and sl.palette[2])
end

-- a preset button drawn the way the New Game screen does it
local function presetDraw(ui, sx, sy)
  if not game.g.colors[ui.props.preset] then return end
  local lit = isPreset(ui.props.preset) or tn.highlighted.ui == ui.id
  presetSlot(sx, sy, lit, game.g.colors[ui.props.preset][2])
  tn.draw.text(ui.props.letter, sx + 5, sy + 5, game.g.colors.font_white, game.g.font_sym)
end

-- a click area with no sprite of its own
local function area(menu, x, y, w, h, kind)
  local ui = tn.class.ui:new(x, y, 'sp_none', menu, kind)
  ui.width, ui.height = w, h
  ui.bbox = { l = 0, t = 0, r = w - 1, b = h - 1, w = w - 1, h = h - 1 }
  return ui
end

local function buildPicker()
  game.g.locale.mudcow_revert = 'Revert'
  game.g.locale.mudcow_save = 'Save'
  game.g.locale.mudcow_done = 'Done'
  local menu = tn.class.menu:new(0, 0, MENU_W, MENU_H, 'sp_menu3', true, true, 'mudcow_dream')
  menu.label = 'DREAM APPEARANCE'
  menu.bbox_mods.l = -12                         -- include the close button
  menu:relative(math.floor((game.g.game_width - MENU_W) / 2), math.floor((game.g.game_height - MENU_H) / 2))
  -- keep its spot on screen after you drag it (like the backpack)
  menu.scripts.move = function(m)
    m.rel_x = m.x - tn.internals.view.draw_x
    m.rel_y = m.y - tn.internals.view.draw_y
  end
  menu.scripts.draw = menuDraw
  menu.scripts.open = function()
    open = true
    drag = nil
    syncFromPalette()
    takeSnapshot()
    selected_slot = nil
  end
  menu.scripts.close = function()
    closePanel()
    game.g.mouse.props.held = false
  end

  local close = tn.class.ui:new(-13, 0, 'sp_button_close', menu, 'close')
  close.scripts.click = function() menu:close() end

  for i, part in ipairs(TARGETS) do
    local btn = area(menu, ROW_X, ROW_Y + (i - 1) * ROW_STEP, BTN_W, BTN_H, 'mudcow_part')
    btn.props.part = part
    btn.scripts.draw = partDraw
    btn.scripts.click = function()
      target = part
      drag = nil
    end
  end

  local sv = area(menu, SV.x, SV.y, SV.w, SV.h, 'mudcow_sv')
  sv.scripts.draw = svDraw
  sv.scripts.click = function() drag = 'sv'; updateDrag() end

  -- the bar plus a few pixels either side so the handle is easy to grab
  local hue = area(menu, HUE.x - 3, HUE.y, HUE.w + 6, HUE.h, 'mudcow_hue')
  hue.scripts.draw = function(ui, sx, sy) hueDraw(ui, sx + 3, sy) end
  hue.scripts.click = function() drag = 'hue'; updateDrag() end

  hex_ui = area(menu, HEX_X, HEX_Y, 140, 16, 'mudcow_hex')
  hex_ui.scripts.draw = hexDraw
  hex_ui.scripts.click = function() if not editing then startEdit() end end

  -- the 8 New Game presets along the footer
  for i, pr in ipairs(PRESETS) do
    local b = tn.class.ui:new(8 + (i - 1) * 14, 158, 'sp_button_color', menu, 'mudcow_preset')
    b.props.preset = pr[1]
    b.props.letter = pr[2]
    b.scripts.draw = presetDraw
    b.scripts.click = function() applyPreset(pr[1]) end
  end

  -- your own 8 slots underneath; left click loads, right click clears
  for i = 1, 8 do
    local b = tn.class.ui:new(8 + (i - 1) * 14, 172, 'sp_button_color', menu, 'mudcow_mypreset')
    b.props.slot = i
    b.scripts.draw = myPresetDraw
    b.scripts.click = function(_, btn)
      if not my_presets then loadMyPresets() end
      if btn == 2 then
        if my_presets[i] then my_presets[i] = false; saveMyPresets() end
      elseif btn == 1 or btn == nil then
        -- select it (Save writes here); a filled one also loads its look
        selected_slot = i
        local sl = my_presets[i]
        if sl then setLook(sl.palette, sl.custom) end
      end
    end
  end

  local save = game.class.ui_button:new(MENU_W - 172, 162, 'sp_button_bed1', menu, 'mudcow_save', 'mudcow_save')
  save.scripts.click = function() saveCurrentLook() end

  local revert = game.class.ui_button:new(MENU_W - 117, 162, 'sp_button_bed1', menu, 'mudcow_revert', 'mudcow_revert')
  revert.scripts.click = function() revertLook() end
  local done = game.class.ui_button:new(MENU_W - 62, 162, 'sp_button_bed1', menu, 'mudcow_done', 'mudcow_done')
  done.scripts.click = function() menu:close() end

  picker = menu
end

-- the game repeats clicks while it thinks the mouse is held; the bed click that
-- opens the picker would otherwise keep clicking through it
local function releaseMouse()
  if game.g.mouse and game.g.mouse.props then game.g.mouse.props.held = false end
end

local function patchEvents()
  -- while typing in the hex box, keys go to the box, not the game
  local orig_key = game.event.key
  game.event.key = function(k, sc, r)
    if editing then
      if k == 'backspace' then
        if edit_fresh then edit_buf = '' else edit_buf = edit_buf:sub(1, -2) end
        edit_fresh = false
      elseif k == 'return' or k == 'kpenter' then finishEdit(true)
      elseif k == 'escape' then finishEdit(false) end
      return nil
    end
    return orig_key(k, sc, r)
  end
  local orig_held = tn.class.input.held
  tn.class.input.held = function(self, key)
    if editing and self == game.g.input then return false end
    return orig_held(self, key)
  end
  -- clicking anywhere but the box applies what was typed
  local orig_mouse = game.event.mouse
  game.event.mouse = function(mtype, ...)
    if editing and mtype == 'pressed' and not (hex_ui and tn.highlighted.ui == hex_ui.id) then
      finishEdit(true)
    end
    return orig_mouse(mtype, ...)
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

----------------------------------------------------------------------------
-- bed menu button
----------------------------------------------------------------------------

local BED_EXTRA = 19            -- one button row (18) + the 1px gap
local LABEL_KEY = 'mudcow_dream_appearance'

local function openPicker()
  if not game.g.player then return end
  releaseMouse()
  -- the game can throw away all menus (e.g. loading a save); rebuild then
  if not picker or tn.internals.menus[picker.id] ~= picker then buildPicker() end
  if not picker.is_open then picker:open() end
end

local function bedDraw(menu, mx, my, bg)
  if bg == true then
    tn.draw.slice('sp_menu_bg', 1, mx + 6, my + 16, 109, 75 + BED_EXTRA)
    tn.draw.text(game.g.locale['bed_sleep_label'], mx + 9, my + 19, nil, nil, 108, 'center')
    tn.draw.slice('sp_menu_bg', 1, mx + 6, my + 98 + BED_EXTRA, 109, 31)
    tn.draw.text(game.g.locale['ui_label_forecast'], mx + 9, my + 99 + BED_EXTRA, nil, nil, 108, 'center')
  end
end

-- add the button to one bed's menu (each bed builds its own menu)
local function patchBed(obj)
  local menu = obj and obj.menu
  if not menu or menu.mudcow_dream then return end
  menu.mudcow_dream = true
  -- push the forecast down to make room
  for _, ui in ipairs(menu.ui) do
    if ui.type == 'bforecast' then
      ui.oy = ui.oy + BED_EXTRA
      ui.ry = ui.ry + BED_EXTRA
      ui.y = ui.y + BED_EXTRA
    end
  end
  local btn = game.class.ui_button:new(8, 94, 'sp_mudcow_button_dream', menu, 'mudcow_dream', LABEL_KEY)
  btn.scripts.click = function()
    menu:close()
    if game.g.player then game.g.player:call('closeInventory') end
    if game.g.gamepad then
      game.g.highlighted_menu = nil
      game.g.highlighted_ui = nil
    end
    openPicker()
  end
  menu:resize(menu.w, menu.h + BED_EXTRA)
  menu.scripts.draw = bedDraw
end

local function patchBeds(id)
  tn.class.texture:new('mudcow_dream_ui', id .. '/dream_button.png')
  tn.class.sprite:new('sp_mudcow_button_dream', 'mudcow_dream_ui', 0, 0, 108, 18, 2)
  game.g.locale[LABEL_KEY] = 'Dream Appearance'
  -- beds made from now on
  local orig_new = game.class.bed.new
  game.class.bed.new = function(...)
    local obj = orig_new(...)
    patchBed(obj)
    return obj
  end
  -- beds that already exist (the save is loaded before mods)
  for _, obj in ipairs(game.g.npc_beds or {}) do patchBed(obj) end
end

M.load = function(id)
  patchEvents()
  patchBeds(id)
  return true
end

M.start = function()
  game.g.locale['mudcow_dream_appearance'] = 'Dream Appearance'
  for _, obj in ipairs(game.g.npc_beds or {}) do patchBed(obj) end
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
  if picker and open and not picker.is_open then closePanel() end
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

M.textinput = function(text)
  if not editing then return end
  for ch in tostring(text):gmatch('%x') do
    if edit_fresh then edit_buf = ''; edit_fresh = false end
    if #edit_buf < 6 then edit_buf = edit_buf .. ch:lower() end
  end
end

M.save = function()
  saveEyes()
end

return M
