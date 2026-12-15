local G = game.g
local H = _H
game.event.key = function(k) end
game.event.mouse = function(mtype) _MOUSE = _MOUSE or {}; _MOUSE[mtype] = (_MOUSE[mtype] or 0) + 1 end
game.world.resetGame=function() end; game.world.saveSettings=function() end
game.ui.getTooltip=function() _TT_OBJ = game.g.highlighted_obj end
game.gamepad = { findJoysticks = function() end }
game.event.gamepad = function() _PAD_GAME = (_PAD_GAME or 0) + 1 end
game.event.scroll = function() _SCROLLS = (_SCROLLS or 0) + 1 end
game.world.pauseGame=function() G.paused = true; G.controller.props.settings.back.props.label = 'ui_menu_savequit'; G.controller.props.settings:open() end
game.world.setWorld=function() end; game.world.loadFromSave=function() end
game.world.spawnCritters=function() end; game.world.spawnMushrooms=function() end
game.class.critter = { deactivate=function() end }
G.input = setmetatable({ config={ UP={'w',''} }, mode=1 }, tn.class.input)
G.audio = { call=function() end }
G.mods = { { id='MudcowPersistentNature', active=true, valid=true }, { id='MudcowCore', active=true, valid=true }, { id='3537675269', active=true, valid=true } }
local function uib(x,y,spr,menu,typ) local b={ox=x,oy=y,type=typ,scripts={},props={},bbox={l=0,t=0,r=20,b=12,w=20,h=12}}; function b:reposition(x,y) self.ox=x self.oy=y end; return b end
game.class.ui_button = { new=function(self,...) return uib(...) end }
local menu = { mods={}, scripts={}, rel_x=215, rel_y=50, back={oy=241, reposition=function(self,x,y) self.ox=x end} }
function menu:relative(x,y) self.rel_x=x self.rel_y=y end
menu.scripts.refresh = function(m)
  m.mods = {}
  for i,info in ipairs(G.mods) do
    local row = { ox=7, oy=77+(m.scroll or 0)+(i-1)*29, voffset_x=0, voffset_y=0, bbox={l=0,t=0,w=202,r=201,b=27,h=27}, scripts={}, props={ mod=info, buttons={} } }
    if info.valid ~= false then table.insert(row.props.buttons, uib(7+152, row.oy+7, 'tick', m, 'mod_activate')); table.insert(row.props.buttons, uib(7+175, row.oy+7, 'cross', m, 'mod_deactivate')) end
    table.insert(m.mods, row)
  end
end
function menu:call(n,...) return self.scripts[n](self,...) end
local cm = { scripts={ draw=function() end }, rel_x=0, rel_y=0 }
function cm:relative(x,y) self.rel_x=x self.rel_y=y end
G.controller = { props = { modding=menu, controls=cm } }
G.game_state='HOME'
-- Core loads first, wildlife after (like the real load order)
local Q = loadMod('' .. MODS .. '/MudcowCore/mod.lua','mods/MudcowCore')
local W = loadMod('' .. MODS .. '/MudcowPersistentNature/mod.lua','mods/MudcowPersistentNature')
Q.step(0.01)  -- notices the new registration and refreshes
local gear = nil
local gears = {}
for _,row in ipairs(menu.mods) do for _,b in ipairs(row.props.buttons) do if b.type=='mudcow_settings' then gears[row.props.mod.id]=true; if row.props.mod.id=='MudcowPersistentNature' then gear={b,row.props.mod.id} end end end end
assert(gear, 'no gear on wildlife')
assert(gears.MudcowCore, 'no gear on Core')
local n=0 for _ in pairs(gears) do n=n+1 end
assert(n==2, 'gear on wrong mods: '..n)
local row1 = menu.mods[1]
assert(row1.props.buttons[1].ox == 7+152+26 and row1.props.buttons[3].ox == 7+155, 'button layout')
assert(menu.rel_x == math.floor((640-241)/2) and menu.back.ox == math.floor((236-145)/2), 'menu not centred')
tn.internals.sprites['sp_ui_mod'] = { texture={}, frames={ love.graphics.newQuad(0,0,202,28), love.graphics.newQuad(0,28,202,28) } }
tn.internals.view = { draw_x=0, draw_y=0 }; tn.highlighted = tn.highlighted or {}
row1.x, row1.y, row1.id = 0, 0, 5; row1.props.mod.title='T'; row1.props.mod.author='A'
row1.scripts.draw(row1)
menu.scripts.draw(menu, 10, 10, true); menu.scripts.draw(menu, 10, 10, false)
-- reload applies saved values
local W2 = loadMod('' .. MODS .. '/MudcowPersistentNature/mod.lua','mods/MudcowPersistentNature')
-- vanilla fix: cards scrolled out of the list window (y 77..231) get no hover,
-- so they can't steal it from Back or the links
G.mods = {}
for i = 1, 8 do G.mods[i] = { id='Mod'..i, active=false, valid=true } end
menu.scroll = -29
menu:call('refresh')
local r = menu.mods
assert(r[1].bbox.t > r[1].bbox.b and r[1].props.buttons[1].bbox.t > r[1].props.buttons[1].bbox.b, 'card above the window still hoverable')
assert(r[2].bbox.t == 0 and r[2].bbox.b == 27, 'visible card was clipped')
assert(r[7].oy == 222 and r[7].bbox.t == 0 and r[7].bbox.b == 9, 'half-visible card not trimmed to the window')
assert(r[7].props.buttons[1].bbox.b == 231 - r[7].props.buttons[1].oy, 'half-visible tick not trimmed')
assert(r[8].bbox.t > r[8].bbox.b and r[8].props.buttons[2].bbox.t > r[8].props.buttons[2].bbox.b, 'card below the window still hoverable')
print('mod list hover clip ok')
-- restart note: shows when a mod's tick differs from how the game started,
-- or a restart = true setting changed; goes away when undone
local NOTE = 'Restart the game to apply mod changes.'
local orig_text = tn.draw.text
local drawn = {}
tn.draw.text = function(t, ...) if t then drawn[t] = true end end
local function noteIn(fn) drawn = {}; fn(); return drawn[NOTE] == true end
local function menuNote() return noteIn(function() menu.scripts.draw(menu, 10, 10, true) end) end
local function panelNote() return noteIn(function() Q.draw('ui') end) end
G.mods = { { id='MudcowPersistentNature', active=true, valid=true }, { id='MudcowCore', active=true, valid=true }, { id='3537675269', active=true, valid=true } }
assert(not menuNote(), 'note shown with nothing changed')
G.mods[3].active = false
assert(menuNote(), 'no note after a mod was switched off')
G.mods[3].active = true
assert(not menuNote(), 'note stayed after the change was undone')
tn.draw.text = orig_text
print('restart note ok')
-- Core setting: hide the yellow (!) on mods not from the Workshop
local core = game.g.mudcow.settings['MudcowCore']
local orig_sprite = tn.draw.sprite
local marks = 0
tn.draw.sprite = function(s, ...) if s == 'sp_book_pingy3' then marks = marks + 1 end end
menu:call('refresh')
local card = menu.mods[1]
card.x, card.y, card.id = 0, 0, 5; card.props.mod.title = 'T'; card.props.mod.author = 'A'
card.props.mod.workshop = false
card.scripts.draw(card)
assert(marks == 1, 'no (!) on a local mod with the setting off')
core.cfg.hide_local_mark = true
marks = 0; card.scripts.draw(card)
assert(marks == 0, '(!) still drawn with the setting on')
core.cfg.hide_local_mark = false
tn.draw.sprite = orig_sprite
print('local mod mark ok')
-- Core setting: Hide HUD key toggles the game's photo mode; Esc leaves it
local function hudMenu() local m = { open_ = true }; function m:open() self.open_ = true end; function m:close() self.open_ = false end; return m end
G.player = { menu = hudMenu(), utility = hudMenu(), gui_tl = hudMenu(), gui_tr = hudMenu(), library = hudMenu() }
G.dev_photo_mode = false
G.game_state = 'GAME'
game.event.key('f1')
assert(G.dev_photo_mode == true and G.player.menu.open_ == false and G.player.library.open_ == false, 'F1 did not hide the HUD')
game.event.key('f1')
assert(G.dev_photo_mode == false and G.player.menu.open_ == true, 'F1 again did not show the HUD')
game.event.key('f1'); game.event.key('escape')
assert(G.dev_photo_mode == false and G.player.gui_tl.open_ == true, 'Esc did not show the HUD')
Q.act.setKey('photo', 1, 'f2')
game.event.key('f1')
assert(G.dev_photo_mode == false, 'old key still toggles')
game.event.key('f2')
assert(G.dev_photo_mode == true, 'new key does not toggle')
game.event.key('escape')
G.game_state = 'HOME'
game.event.key('f2')
assert(G.dev_photo_mode == false, 'toggled on the title screen')
Q.act.setKey('photo', 1, nil)
print('hide hud ok')
-- menu centring: every menu takes Settings' top edge and is centred on its panel
local function mkmenu(rx, ry)
  local m = { rel_x = rx, rel_y = ry, scripts = {}, props = {} }
  function m:relative(x, y) self.rel_x, self.rel_y = x, y end
  return m
end
local settings_m = mkmenu(math.floor((640-190)/2), 50)
local a11y_m, ach_m = mkmenu(199, 67), mkmenu(181, 85)
a11y_m.back = { ox = 48, oy = 220 }; function a11y_m.back:reposition(x, y) self.ox, self.oy = x, y end
local seen = {}
a11y_m.scripts.draw = function(m, mx, my, bg)
  tn.draw.sprite('sp_button_name', 1, mx + (242-140)/2, my - 18)
  tn.draw.text('Accessibility', mx, my - 17, nil, nil, 242, 'center')
end
G.controller.props.settings, G.controller.props.a11y, G.controller.props.achievements = settings_m, a11y_m, ach_m
local orig_spr, orig_txt = tn.draw.sprite, tn.draw.text
Q.step(0.01)
assert(a11y_m.rel_x == math.floor((640-247)/2) and a11y_m.rel_y == 50, 'a11y not centred / not at Settings top')
assert(ach_m.rel_x == math.floor((640-283)/2) and ach_m.rel_y == 50, 'achievements not centred / not at Settings top')
assert(menu.rel_y == 50, 'modding not at Settings top')
tn.draw.sprite = function(id, f, x) seen.spr = x end
tn.draw.text = function(t, x) seen.txt = x end
a11y_m.scripts.draw(a11y_m, a11y_m.rel_x, 0, true)
tn.draw.sprite, tn.draw.text = orig_spr, orig_txt
-- banner lands exactly on Settings' banner (its rel_x + 25); the game's title
-- text (242 wide, centred) moves with it, so its centre is the banner's centre
local want = settings_m.rel_x + 25
assert(seen.spr == want and seen.txt + 121 == want + 70, 'a11y banner not on Settings banner: ' .. tostring(seen.spr) .. ' ' .. tostring(seen.txt))
assert(a11y_m.back.ox + a11y_m.rel_x == settings_m.rel_x + 20, 'a11y Back not on Settings buttons')
assert(menu.back.ox + menu.rel_x == settings_m.rel_x + 20, 'modding Back not on Settings buttons')
assert(tn.draw.sprite == orig_spr, 'draw functions not restored')
G.controller.props.settings, G.controller.props.a11y, G.controller.props.achievements = nil, nil, nil
print('menu centring ok')
-- pause menu: Escape in game opens it instead of Settings; its buttons open the
-- title-screen menus, whose Back / Escape come back to it
local function omenu()
  local m = { is_open = false, scripts = {}, props = {}, rel_x = 0, rel_y = 0 }
  function m:open() self.is_open = true end
  function m:close() self.is_open = false end
  function m:relative(x, y) self.rel_x, self.rel_y = x, y end
  return m
end
tn.class.menu = { new = function() return omenu() end }
local made_btns = {}
game.class.controller = {}
function game.class.controller:createButton(x, y, m, props)
  local b = { ox = x, oy = y, props = { label = props.label }, scripts = {}, type = props.type, reposition = function(self, nx, ny) self.ox, self.oy = nx, ny end, getMenu = function() return m end }
  table.insert(made_btns, b)
  return b
end
local vanilla_back = 0
for _, name in ipairs({ 'settings', 'achievements', 'modding' }) do
  local m = G.controller.props[name] or omenu()
  if not m.open then m.open = function(self) self.is_open = true end; m.close = function(self) self.is_open = false end end
  m.is_open = false
  m.back = m.back or {}
  m.back.props = m.back.props or {}
  m.back.scripts = m.back.scripts or {}
  m.back.scripts.click = function() vanilla_back = vanilla_back + 1 end
  m.back.mudcow_pause_back = nil
  G.controller.props[name] = m
end
local saved_settings = G.controller.props.settings
saved_settings.rel_x, saved_settings.rel_y = 225, 50
G.controller.props.controls = G.controller.props.controls or cm
G.controller.props.a11y = omenu()
G.player = { props = { open = false }, menu = hudMenu(), utility = hudMenu(), gui_tl = hudMenu(), gui_tr = hudMenu(), library = hudMenu() }
G.input.config.ESCAPE = { 'escape', '' }
local esc_down = false
local orig_isdown = love.keyboard.isDown
love.keyboard.isDown = function(k) if k == 'escape' then return esc_down end return orig_isdown(k) end
local function esc() esc_down = true; game.event.key('escape'); esc_down = false end
G.game_state = 'GAME'; G.paused = false
Q.step(0.01)
local labels = {}
for _, b in ipairs(made_btns) do if b.type == 'mudcow_pause' then table.insert(labels, b.props.label) end end
assert(table.concat(labels, ',') == 'mudcow_menu_resume,ui_menu_settings,achievements_title,modding_title,ui_menu_savequit', 'pause buttons: ' .. table.concat(labels, ','))
assert(G.locale.mudcow_menu_resume == 'Resume', 'no Resume label')
local function pbtn(label) for _, b in ipairs(made_btns) do if b.props.label == label and b.type == 'mudcow_pause' then return b end end end
local C = G.controller.props
game.world.pauseGame()
local pm = nil
for _, b in ipairs(made_btns) do if b.type == 'mudcow_pause' then pm = true end end
assert(G.paused and not C.settings.is_open, 'Settings opened instead of the pause menu')
-- paused: the world can't be pointed at or clicked
G.highlighted_obj = { oid = 'tree1' }; tn.highlighted.obj = 7
game.ui.getTooltip()
assert(_TT_OBJ == nil and G.highlighted_obj == nil, 'world still highlighted under the pause menu')
_MOUSE = {}; tn.highlighted.obj = 7
game.event.mouse('pressed', 0, 0, 1)
assert((_MOUSE.pressed or 0) == 0 and tn.highlighted.obj == nil, 'world click went through the pause menu')
game.event.mouse('released', 0, 0, 1)
assert(_MOUSE.released == 1, 'release blocked while paused')
-- gamepad: the pause menu highlights Resume; the d-pad moves (the game's
-- findUI), B resumes; the game never sees those presses
do
  local pad = { getGUID = function() return 'PAD1' end }
  local resume = pbtn('mudcow_menu_resume')
  local settings_b = pbtn('ui_menu_settings')
  game.ui.findUI = function(menu, dir) return dir == 'down' and settings_b or resume end
  G.gamepad = true
  G.highlighted_ui = nil
  Q.step(0.01)
  assert(G.highlighted_ui == resume, 'pause menu: Resume not highlighted on a gamepad')
  _PAD_GAME = 0
  game.event.gamepad('pressed', pad, 'dpdown')
  assert(G.highlighted_ui == settings_b, 'd-pad did not move the highlight')
  game.event.gamepad('pressed', pad, 'dpdown2')
  game.event.gamepad('pressed', pad, 'dpdown2')   -- stick held: moves once
  game.event.gamepad('released', pad, 'dpdown2')
  game.event.gamepad('pressed', pad, 'b')
  assert(G.paused, 'B (Back) closed the pause menu')
  game.event.gamepad('pressed', pad, 'back')      -- the Pause button does
  assert(not G.paused, 'Pause button did not resume')
  assert(_PAD_GAME == 0, 'the game handled presses meant for the pause menu')
  -- Pause is locked (her plan): it can't move to Start
  Q.setPadBind('pause', 'start')
  assert(Q.padBindOf('pause') == 'back', 'Pause was rebound')
  G.gamepad = false
  game.world.pauseGame()
end
-- Settings from the pause menu, Back returns to the pause menu
pbtn('ui_menu_settings').scripts.click()
assert(C.settings.is_open and C.settings.back.props.label == 'ui_menu_back', 'Settings not opened with Back')
C.settings.back.scripts.click(C.settings.back)
assert(not C.settings.is_open and vanilla_back == 0, 'Settings Back did not come back to the pause menu')
-- Achievements, Back (Q) returns to the pause menu
pbtn('achievements_title').scripts.click()
assert(C.achievements.is_open, 'Achievements not opened')
game.event.key('q')
assert(not C.achievements.is_open and G.paused, 'Back did not return from Achievements')
-- Modding
pbtn('modding_title').scripts.click()
assert(C.modding.is_open, 'Modding not opened')
C.modding.back.scripts.click(C.modding.back)
assert(not C.modding.is_open, 'Modding Back did not return')
-- Escape on the pause menu resumes
G.player.menu.open_ = false
esc()
assert(not G.paused and G.player.menu.open_, 'Escape did not resume')
-- Back is its own action (her call): moved to Backspace, it doesn't close the
-- pause menu (only Close Menu/s or Resume do); Escape (Close Menu/s) while
-- paused closes every menu and resumes (the game's own Escape left it paused
-- with no menu and no HUD)
Q.setKeyBind('BACK_MAIN', 'backspace')
game.world.pauseGame()
game.event.key('backspace')
assert(G.paused, 'Back closed the pause menu')
pbtn('ui_menu_settings').scripts.click()
Q.step(0.01)
esc()
assert(not G.paused and not C.settings.is_open, 'Close Menu/s did not close Settings and resume')
-- safety net: paused with no menu open resumes
G.paused = true
Q.step(0.01)
assert(not G.paused, 'stuck paused with no menu')
Q.setKeyBind('BACK_MAIN', nil)
-- the game's own column takes a key already in use (any key may do several things)
G.input.config.INVENTORY = G.input.config.INVENTORY or { 'e', 'start' }
G.input.config.TARGET = G.input.config.TARGET or { 'q', '' }
assert(G.input:remap('TARGET', 1, G.input.config.INVENTORY[1]) == true and G.input.config.TARGET[1] == G.input.config.INVENTORY[1], 'game column refused a key in use')
G.input.config.TARGET[1] = 'q'
print('back + duplicates ok')
-- Resume button
game.world.pauseGame()
pbtn('mudcow_menu_resume').scripts.click()
assert(not G.paused, 'Resume did not resume')
-- Save & Quit
local saved_file = nil
game.world.saveGame = function(f) saved_file = f end
game.world.pauseGame()
pbtn('ui_menu_savequit').scripts.click()
assert(G.game_savequit == true and saved_file == G.settings.file, 'Save & Quit did not save')
-- on the title screen the Back buttons work as before
G.game_state = 'HOME'
C.settings.back.scripts.click(C.settings.back)
assert(vanilla_back == 1, 'title-screen Back changed')
-- unpaused: the world works again
G.game_state = 'GAME'; G.paused = false
G.highlighted_obj = { oid = 'tree1' }
game.ui.getTooltip()
assert(_TT_OBJ ~= nil, 'world blocked while not paused')
_MOUSE = {}
game.event.mouse('pressed', 0, 0, 1)
assert(_MOUSE.pressed == 1, 'world click blocked while not paused')
G.highlighted_obj = nil; G.game_state = 'HOME'
Q.step(0.01)
love.keyboard.isDown = orig_isdown
G.paused = false; G.game_savequit = false
-- tabbed Settings: replaces the game's Settings and Accessibility windows
local menus_made = {}
tn.class.menu = { new = function(self, x, y, w, h, spr, a, b, id) local m = omenu(); m.ui_id = id; menus_made[id] = m; return m end }
local all_btns = {}
local old_new = game.class.ui_button.new
game.class.ui_button = { new = function(self, x, y, spr, m, typ)
  local b = uib(x, y, spr, m, typ)
  b.sprite_id, b.sprite_frame, b.menu = spr, 1, m
  b.destroy = function(self) self.destroyed = true end
  table.insert(all_btns, b)
  return b
end }
game.class.ui_language = { new = function(self, x, y, m, lang) return { lang = lang, menu = m, destroy = function() end } end }
G.language_list = { 'en', 'fr' }
G.settings.music, G.settings.sfx, G.settings.ambience = 5, 5, 5
G.settings.fullscreen, G.settings.borderless, G.settings.vsync = false, false, true
G.settings.hotscroll, G.settings.bookscroll = 'l', 'u'
G.settings.a11y = { remove_rng = false, hc_books = false }
local saves = 0
game.world.saveSettings = function() saves = saves + 1 end
game.ui.queueWindowChange = function() end
love.graphics.getDimensions = function() return 1280, 720 end
G.audio = { call = function() end, props = {} }
local C = G.controller.props
C.home = omenu(); C.a11y = omenu(); C.controls = C.controls or cm
if not C.controls.open then C.controls.open = function(self) self.is_open = true end; C.controls.close = function(self) self.is_open = false end end
C.controls.is_open = false
C.controls.back = { props = {}, scripts = { click = function() end } }
G.game_state = 'HOME'; G.paused = false
Q.step(0.01)
local function live(typ, m) local out = {} for _, b in ipairs(all_btns) do if b.type == typ and not b.destroyed and (m == nil or b.menu == m) then table.insert(out, b) end end return out end
-- the game's Settings opening shows ours instead, on the General tab
C.settings.is_open = true
Q.step(0.01)
local SM = nil
for _, t in ipairs(live('mudcow_set_tab')) do if t.menu ~= C.controls then SM = t.menu end end
assert(SM, 'settings menu not opened')
assert(not C.settings.is_open and SM.is_open, 'vanilla Settings not replaced')
assert(#live('mudcow_set_tab', SM) == 6, 'tabs: ' .. #live('mudcow_set_tab', SM))
assert(live('mudcow_set_tab', SM)[1].scripts.tooltip().title == 'General', 'tab tooltip')
local tk = {}
for _, t in ipairs(live('mudcow_set_tab', SM)) do local k = t.scripts.tooltip().key; assert(k and not tk[k], 'tab tooltips share a cache key'); tk[k] = true end
-- General: music arrows, help tooltips, display toggles, language flags
local helps = live('mudcow_set_help', SM)
assert(#helps == 6 and helps[1].scripts.tooltip().desc ~= '', 'General help buttons: ' .. #helps)
local btns = live('mudcow_set_btn', SM)
btns[2].scripts.click()   -- music +
assert(G.settings.music == 6 and G.audio.props.music_level == 6 and saves > 0, 'music + did not change the volume')
btns[7].scripts.click()   -- fullscreen tick (music -,+ sfx -,+ amb -,+ then fullscreen on)
assert(G.settings.fullscreen == true, 'fullscreen not set')
Q.step(0.01)
assert(btns[7].sprite_frame == 3 and btns[8].sprite_frame == 1, 'toggle frames not synced')
-- gamepad: RB / LB cycle the main tabs (banner follows); the d-pad skips the tabs
do
  local pad = { getGUID = function() return 'PAD1' end }
  local banner = nil
  local ot = tn.draw.text
  local function bannerNow()
    banner = nil
    tn.draw.text = function(t) if type(t) == 'string' and t:find(' Settings$') then banner = t end end
    SM.scripts.draw(SM, 0, 0, true)
    tn.draw.text = ot
    return banner
  end
  assert(bannerNow() == 'General Settings', 'start tab: ' .. tostring(banner))
  game.event.gamepad('pressed', pad, 'rightshoulder'); game.event.gamepad('released', pad, 'rightshoulder')
  assert(bannerNow() == 'Gameplay Settings', 'RB did not go to the next tab: ' .. tostring(banner))
  game.event.gamepad('pressed', pad, 'leftshoulder'); game.event.gamepad('released', pad, 'leftshoulder')
  game.event.gamepad('pressed', pad, 'leftshoulder'); game.event.gamepad('released', pad, 'leftshoulder')
  assert(bannerNow() == 'Accessibility Settings', 'LB did not wrap to the last tab: ' .. tostring(banner))
  -- the d-pad: findUI never sees the tab buttons
  local saw_tab = false
  local of = game.ui.findUI
  game.ui.findUI = function(menu, dir)
    for _, u in ipairs(menu.ui or {}) do if u.visible ~= false and u.mudcow_tab_id then saw_tab = true end end
    return nil
  end
  SM.ui = live('mudcow_set_tab', SM)
  G.highlighted_ui = SM.ui[1]
  SM.ui[1].getMenu = function() return SM end
  game.event.gamepad('pressed', pad, 'dpdown'); game.event.gamepad('released', pad, 'dpdown')
  assert(not saw_tab, 'the d-pad could still reach the tabs')
  SM.ui = nil; game.ui.findUI = of
  game.event.gamepad('pressed', pad, 'rightshoulder'); game.event.gamepad('released', pad, 'rightshoulder')
end
-- Accessibility from the game opens our Accessibility tab
SM:close(); C.a11y.is_open = true
Q.step(0.01)
assert(SM.is_open and not C.a11y.is_open, 'Accessibility not redirected')
local ab = live('mudcow_set_btn', SM)
assert(#ab == 10, 'a11y tab rows: ' .. #ab)
ab[1].scripts.click()
assert(G.settings.a11y.hc_books == true, 'High Contrast Books not set')
assert(live('mudcow_set_help', SM)[1].scripts.tooltip().title == 'a11y5_name', 'a11y help uses the game text')
-- Gameplay tab: scroll pairs and a11y rows
live('mudcow_set_tab', SM)[2].scripts.click()
local gb = live('mudcow_set_btn', SM)
gb[2].scripts.click()
assert(G.settings.hotscroll == 'r', 'hotbar scroll not set')
-- other mods add rows to a tab (and they leave the wrench panel)
G.mudcow.settings.TestMod = { title = 'T', cfg = { fast = false }, file = 'mudcow_settings_TestMod.json',
  items = { { key = 'fast', label = 'Fast thing', type = 'toggle', tab = 'gameplay', tip = 'Makes things fast.' } } }
Q.step(0.01)
local mb = live('mudcow_set_btn', SM)
assert(#mb == 15, 'mod row not added: ' .. #mb)   -- 4 scroll + 4 a11y + Core's fill priority (1), refill (2), auto target (2) + this one (2)
mb[14].scripts.click()
assert(G.mudcow.settings.TestMod.cfg.fast == true and H.store['mudcow_settings_TestMod.json'].fast == true, 'mod row not saved')
-- other mods add tabs
G.mudcow.settings_tabs.TestTab = { title = 'Test Tab', icon = 'log' }
Q.step(0.01)
assert(#live('mudcow_set_tab', SM) == 7, 'mod tab not added')
-- Keybinds tab (step 6): Core's own, built from the action table
local function B(id, f) local b = H.store['mudcow_binds.json'] return b and b[id] and b[id][f] end
live('mudcow_set_tab', SM)[4].scripts.click()
assert(SM.is_open and not C.controls.is_open, 'Keybinds not our own tab')
local function keySlots()
  local out = {}
  for _, b in ipairs(live('mudcow_set_btn', SM)) do if b.mudcow_key_slot then table.insert(out, b) end end
  return out
end
local function subtabBtns()
  local out = {}
  for _, b in ipairs(live('mudcow_set_btn', SM)) do if b.mudcow_subtab then table.insert(out, b) end end
  return out
end
-- Menu subtab: Pause, Select (locked: a (?) only), Back, Proceed, the tab and subtab actions
assert(#subtabBtns() == 3, 'subtabs: ' .. #subtabBtns())
assert(#live('mudcow_set_help', SM) == 8, 'menu rows: ' .. #live('mudcow_set_help', SM))
local ks = keySlots()
assert(#ks == 12 and ks[1].mudcow_key_slot[1] == 'back' and ks[1].mudcow_key_slot[2] == 1, 'key slots: ' .. #ks)
-- click waits; a key binds it (any key, even one in use)
ks[1].scripts.click(ks[1], 1)
game.event.key('k')
assert(B('back', 'key1') == 'k', 'Back not bound to K')
ks[2].scripts.click(ks[2], 1)
game.event.mouse('pressed', 0, 0, 5)
assert(B('back', 'key2') == 'mouse5', 'mouse 5 not bound while waiting')
ks[2].scripts.click(ks[2], 1)
game.event.scroll(0, 1)
assert(B('back', 'key2') == 'wheel', 'the wheel not bound while waiting')
ks[2].scripts.click(ks[2], 3)      -- middle click: unbound
assert(select(2, Q.act.keys('back')) == '', 'middle click did not unbind')
ks[1].scripts.click(ks[1], 2)      -- right click: its default
assert(B('back', 'key1') == nil, 'right click did not reset')
-- Escape while waiting cancels; Delete binds like any other key
ks[3].scripts.click(ks[3], 1)
game.event.key('escape')
assert(B('proceed', 'key1') == nil and SM.is_open, 'Escape while waiting did not just cancel')
ks[3].scripts.click(ks[3], 1)
game.event.key('delete')
assert(B('proceed', 'key1') == 'delete', 'Delete not bindable')
-- Reset Mappings: every keyboard bind back (gamepad buttons stay)
Q.act.setPad('proceed', 'y')
for _, b in ipairs(made_btns) do if b.type == 'mudcow_set_reset' and not b.destroyed then b.scripts.click() end end
assert(B('proceed', 'key1') == nil and B('proceed', 'pad') == 'y', 'Reset Mappings (keyboard)')
Q.act.setPad('proceed', nil)
-- Gameplay subtab: 16 rows, 10 fit; the wheel scrolls the list
subtabBtns()[2].scripts.click()
Q.step(0.01)
assert(#live('mudcow_set_help', SM) == 10, 'rows shown: ' .. #live('mudcow_set_help', SM))
assert(keySlots()[1].mudcow_key_slot[1] == 'interact', 'first slot: ' .. keySlots()[1].mudcow_key_slot[1])
local scrolls0 = _SCROLLS or 0
for _ = 1, 9 do game.event.scroll(0, -1) end
assert((_SCROLLS or 0) == scrolls0, 'the wheel reached the game over Settings')
assert(keySlots()[1].mudcow_key_slot[1] == 'hop' and #live('mudcow_set_help', SM) == 10, 'scrolled to: ' .. keySlots()[1].mudcow_key_slot[1])
game.event.scroll(0, 1)
assert(keySlots()[1].mudcow_key_slot[1] == 'tongue', 'scroll up: ' .. keySlots()[1].mudcow_key_slot[1])
-- locked rows draw a dimmed slot (Movement: W A S D)
for _ = 1, 9 do game.event.scroll(0, 1) end
local keys_drawn = 0
local os4 = tn.draw.sprite
tn.draw.sprite = function(id) if id == 'sp_mudcow_key_s' then keys_drawn = keys_drawn + 1 end end
SM.scripts.draw(SM, 0, 0, true)
tn.draw.sprite = os4
assert(keys_drawn == 4, 'Movement not drawn as W A S D: ' .. keys_drawn)
-- Gamepad tab: its two settings at the top of the Menu subtab, then a slot per action
live('mudcow_set_tab', SM)[5].scripts.click()
subtabBtns()[1].scripts.click()
Q.step(0.01)
local pslots = {}
for _, b in ipairs(live('mudcow_set_btn', SM)) do if b.mudcow_pad_job then table.insert(pslots, b) end end
-- (2 settings rows of 21 and 8 of 18 don't all fit: the last is scrolled off)
assert(#pslots == 5 and pslots[1].mudcow_pad_job == 'back', 'pad slots: ' .. #pslots)
assert(#live('mudcow_set_help', SM) == 9, 'gamepad menu rows: ' .. #live('mudcow_set_help', SM))
local tick = nil
for _, b in ipairs(live('mudcow_set_btn', SM)) do if b.sprite_id == 'sp_button_check_tick' then tick = tick or b end end
tick.scripts.click()
assert(H.store['mudcow_settings_MudcowCore.json'].swap_sticks == true, 'Swap Gamepad Sticks not on the Gamepad tab')
G.mudcow.settings.MudcowCore.cfg.swap_sticks = false
pslots[2].scripts.click(pslots[2], 1)
local pad = { getGUID = function() return 'PAD1' end }
game.event.gamepad('pressed', pad, 'y'); game.event.gamepad('released', pad, 'y')
assert(B('proceed', 'pad') == 'y', 'Proceed not bound to Y: ' .. tostring(B('proceed', 'pad')))
for _, b in ipairs(made_btns) do if b.type == 'mudcow_set_reset' and not b.destroyed then b.scripts.click() end end
assert(B('proceed', 'pad') == nil, 'Reset Mappings (gamepad)')
-- the game's Controls window opens our Keybinds tab
SM:close(); C.controls.is_open = true
Q.step(0.01)
assert(SM.is_open and not C.controls.is_open, 'the game Controls window not replaced')
print('keybinds tabs ok')
-- Escape leaves Settings: title screen -> home
G.input.config.ESCAPE = { 'escape', '' }
local orig_isdown2 = love.keyboard.isDown
love.keyboard.isDown = function(k) return k == 'escape' end
game.event.key('escape')
love.keyboard.isDown = orig_isdown2
assert(not SM.is_open and C.home.is_open, 'Escape did not leave Settings to the title menu')
-- Back in game -> pause menu
G.game_state = 'GAME'; G.paused = true
C.settings.is_open = true
Q.step(0.01)
local back_btn = nil
for _, x in ipairs(made_btns) do if x.type == 'mudcow_set_back' then back_btn = x end end
back_btn.scripts.click()
assert(not SM.is_open, 'Back did not leave Settings in game')
G.game_state = 'HOME'; G.paused = false
G.mudcow.settings.TestMod = nil; G.mudcow.settings_tabs.TestTab = nil
print('settings tabs ok')
-- a mod's wrench opens its settings in the same window: no tabs, (?) help,
-- tick / cross, wrapped labels; Back / Escape return to the Modding menu
menu.open = function(self) self.is_open = true end
menu.close = function(self) self.is_open = false end
menu.is_open = true
G.game_state = 'HOME'
G.mods = { { id='MudcowPersistentNature', active=true, valid=true }, { id='MudcowCore', active=true, valid=true } }
menu:call('refresh')
local function gearOf(id)
  for _,row in ipairs(menu.mods) do for _,bt in ipairs(row.props.buttons) do if bt.type=='mudcow_settings' and row.props.mod.id==id then return bt end end end
end
tn.internals.font_char_active = {
  getHeight = function() return 10 end,
  getLineHeight = function() return 1 end,
  getWrap = function(self, text, w)
    local n = math.max(1, math.ceil(#text * 6 / w)); local t = {}
    for i = 1, n do t[i] = 'l' end
    return w, t
  end,
}
local pn = G.mudcow.settings['MudcowPersistentNature']
local old_label = pn.items[1].label
pn.items[1].label = string.rep('x', 40)    -- 240 px: two lines in 168
gearOf('MudcowPersistentNature').scripts.click()
assert(not menu.is_open and SM.is_open, 'wrench did not open the settings window')
assert(#live('mudcow_set_tab', SM) == 0, 'tabs shown for a mod')
local ph = live('mudcow_set_help', SM)
assert(#ph == 4, 'help buttons: ' .. #ph)
assert(ph[2].oy - ph[1].oy == 21 + 10 - 5, 'row below a wrapped label not moved down: ' .. (ph[2].oy - ph[1].oy))
assert(ph[1].scripts.tooltip().desc ~= '', 'no help text')
local pb = live('mudcow_set_btn', SM)
pb[2].scripts.click()   -- insects_stay: cross
assert(H.store['mudcow_settings_MudcowPersistentNature.json'].insects_stay == false, 'toggle not saved')
local mi = pn.cfg.max_insects
pb[8].scripts.click()   -- max_insects: +
assert(pn.cfg.max_insects == mi + 50, 'number not changed')
-- restart note in the window for a restart = true setting
local NOTE2 = 'Restart the game to apply mod changes.'
pn.items[2].restart = true
local seen_note = false
local ot = tn.draw.text
pb[4].scripts.click()   -- mushrooms_stay: cross
tn.draw.text = function(t) if t == NOTE2 then seen_note = true end end
SM.scripts.draw(SM, 0, 0, true)
tn.draw.text = ot
assert(seen_note, 'no restart note after a restart setting changed')
pb[3].scripts.click()   -- put it back
pn.items[2].restart = nil
-- Escape: back to the Modding menu
local oid = love.keyboard.isDown
love.keyboard.isDown = function(k) return k == 'escape' end
game.event.key('escape')
love.keyboard.isDown = oid
assert(not SM.is_open and menu.is_open, 'Escape did not return to the Modding menu')
pn.items[1].label = old_label
-- Core's wrench keeps only the settings without a tab, and the ones in both (Auto Target)
gearOf('MudcowCore').scripts.click()
assert(#live('mudcow_set_help', SM) == 3, 'Core wrench rows: ' .. #live('mudcow_set_help', SM))
live('mudcow_set_btn', SM)[6].scripts.click()   -- Auto Target: cross
assert(H.store['mudcow_settings_MudcowCore.json'].auto_target == false, 'Auto Target not set from the wrench')
live('mudcow_set_btn', SM)[5].scripts.click()   -- and back on
local back1 = nil
for _, x in ipairs(made_btns) do if x.type == 'mudcow_set_back' then back1 = x end end
back1.scripts.click()
-- Inventory Fill Priority (Gameplay tab) switches Hotbar / Inventory
C.settings.is_open = true
Q.step(0.01)
live('mudcow_set_tab', SM)[2].scripts.click()
local core_set = G.mudcow.settings.MudcowCore
local choices = {}
for _, b in ipairs(live('mudcow_set_btn', SM)) do if b.sprite_id == 'sp_button_controls_l' then table.insert(choices, b) end end
local choice = choices[1]
assert(choice, 'no choice button')
local before = core_set.cfg.inv_first
choice.scripts.click()
assert(core_set.cfg.inv_first == not before, 'choice did not switch')
choice.scripts.click()
assert(core_set.cfg.inv_first == before, 'choice did not switch back')
local back2 = nil
for _, x in ipairs(made_btns) do if x.type == 'mudcow_set_back' then back2 = x end end
back2.scripts.click()
assert(not SM.is_open and C.home.is_open, 'Back did not leave Settings')
tn.internals.font_char_active = nil
print('mod settings window ok')
-- an item with no category (a prop left over from Renovation) gets "Unknown"
-- before the game builds its slot tooltip (it crashed on nil)
G.dictionary.decor149 = { oid = 'decor149', decor = true }
G.highlighted_ui = { type = 'slot', props = { item = 'decor149' } }
game.ui.getTooltip()
assert(G.dictionary.decor149.category == 'mudcow_unknown' and G.locale.category_mudcow_unknown == 'Unknown', 'uncategorised item not given Unknown')
G.highlighted_ui = nil
print('pause menu ok')
print('settings ok')
