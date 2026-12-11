local H = _H
local G = game.g
-- world + classes
game.class.critter = {
  deactivate = function(self) self:destroy() end,
  destroy = function(self) G.critters[self.oid] = (G.critters[self.oid] or 0) - 1; G.critters.total = G.critters.total - 1 end,
}
local function newCritter(oid,x,y)
  local o = H.mkobj(oid,x,y)
  for k,v in pairs(game.class.critter) do o.scripts[k]=v end
  G.critters[oid]=(G.critters[oid] or 0)+1; G.critters.total=G.critters.total+1
  return o
end
game.class.critter.new = function(self,x,y,oid) return newCritter(oid,x,y) end
game.class.item = { new=function(self,x,y,oid,c,st) local o=H.mkobj('item',x,y); o.props.item=oid; return o end }
game.class.obj = { new=function(self,x,y,def,l) local o=H.mkobj(def.oid,x,y); o.layer=l or 0; return o end }
game.world.spawnCritters = function() game.class.critter:new(10,10,'critter1') end
game.world.spawnMushrooms = function() error('vanilla spawnMushrooms should be replaced') end
game.world.setWorld = function(state) G.world=state for _,s in ipairs(G.mushspawns) do s.props.moid=''; s.props.blooming=false; s.disabled=true end end
game.world.loadFromSave = function() end
game.world.resetGame = function() end
game.world.getClimate = function() return 4,3 end
G.psystem_aobj = { createRegion=function() end }
G.audio = { call=function() end }
G.player = H.mkobj('player',100,100)
G.player.props.palette = {G.colors.player[1],G.colors.player[2],G.colors.player[3],G.colors.player[4],G.colors.player[5],G.colors.player[6]}
local hand = { props={ item='' } }
G.player.scripts.equipped = function() return hand end
local keylog = {}
game.event.key = function(k) table.insert(keylog,k) end
local mouselog = {}
game.event.mouse = function(t,x,y,b) table.insert(mouselog,t..b) end
G.input = setmetatable({ config={ UP={'w',''}, DOWN={'s',''}, SHIFT={'lshift',''}, INVENTORY={'e','start'} }, mode=1 }, tn.class.input)

-- mushroom spawns
for i=1,3 do local s=H.mkobj('spawn',i*16,32); s.props.moid=''; s.props.blooming=false; s.props.type='grass'; s.props.tile='grass'; s.in_bounds=true; table.insert(G.mushspawns,s) end
-- a critter made before mods load
local early = newCritter('critter1', 5000, 5000)

----------------------------------------------------------------
local W = loadMod('' .. MODS .. '/MudcowPersistentNature/mod.lua','mods/MudcowPersistentNature')
early:call('deactivate'); assert(not early.destroyed, 'early critter destroyed')
local c = newCritter('critter1', 0, 0); c.scripts.deactivate = game.class.critter.deactivate
c:call('deactivate'); assert(not c.destroyed, 'new critter destroyed')
game.world.spawnCritters()
assert(G.critters.critter1 == 3, 'count '..tostring(G.critters.critter1))
game.world.spawnMushrooms()
local filled=0 for _,s in ipairs(G.mushspawns) do if s.props.moid~='' then filled=filled+1 end end
print('mushrooms spawned', filled)
G.mushspawns[1].props.moid='mushroom1'; G.mushspawns[1].props.blooming=true
game.world.getClimate = function() return 1,1 end
game.world.spawnMushrooms()
assert(G.mushspawns[1].props.moid=='mushroom1','despawned on condition change')
game.world.setWorld('dream')
assert(G.mushspawns[1].props.moid=='mushroom1','lost on world swap')
W.save()
-- simulate reload: clear and start
for _,s in ipairs(G.mushspawns) do s.props.moid='' end
game.world.loadFromSave()
W.start()
assert(G.mushspawns[1].props.moid=='mushroom1','not restored after load')
assert(G.mushspawns[1].props.blooming==true,'bloom not restored')
print('wildlife ok')

----------------------------------------------------------------
local moved = {}
local cm = { is_open=true, rel_x=0, rel_y=0, scripts={ draw=function() end },
  reset={ oy=186, reposition=function() end, scripts={ click=function() end } } }
function cm:relative(x,y) self.rel_x=x; self.rel_y=y end
G.controller = { props = { controls = cm } }
game.world.saveSettings = function() end
local D = loadMod('' .. MODS .. '/MudcowQoL/mod.lua','mods/MudcowQoL')
G.game_state='HOME'
D.step(0.01); cm.scripts.draw(cm, 100, 50, false)
G.mouse.x, G.mouse.y = 100+134+60+3, 50+5+3     -- UP second slot
game.event.mouse('pressed',0,0,1); game.event.key('x')
game.event.key('f9')  -- no panel any more: just passes through
G.game_state='GAME'
assert(G.input:held('UP') == true, 'secondary not held')
assert(G.input:held('DOWN') == false)
print('dual binds ok, store:', H.store['dual_binds.json'].UP)
D.step(1)

----------------------------------------------------------------
local C = loadMod('' .. MODS .. '/MudcowDreamAppearance/mod.lua','mods/MudcowDreamAppearance')
C.start()
game.event.key('f7')
C.draw('ui')
local px = math.floor((640-256)/2); local py = math.floor((360-148)/2)
-- skin: click in SV square
G.mouse.x, G.mouse.y = px+8+60, py+46+10
game.event.mouse('pressed',0,0,1); C.step(0.1)
local pal = G.player.props.palette
print('skin', pal[1][1],pal[1][2],pal[1][3], pal[2][1],pal[2][2],pal[2][3], pal[3][1],pal[3][2],pal[3][3])
assert(G.colors.player[1][1]==79, 'default palette mutated')
game.event.mouse('released',0,0,1)
local function tab(i)
  local W = { 34, 34, 58, 50, 42, 34, 62, 42, 38 }; local R = { 1, 1, 1, 1, 1, 2, 2, 2, 2 }
  local x = px + 8
  for j = 1, i - 1 do if R[j] == R[i] then x = x + W[j] + 4 end end
  G.mouse.x, G.mouse.y = x + 3, py + 16 + (R[i]-1)*14 + 3
  game.event.mouse('pressed',0,0,1); game.event.mouse('released',0,0,1)
end
local function pick(dx, dy)
  G.mouse.x, G.mouse.y = px+8+dx, py+46+dy
  game.event.mouse('pressed',0,0,1); game.event.mouse('released',0,0,1); C.step(0.1)
end
tab(6); pick(20, 20)    -- eyes
tab(7); pick(40, 40)    -- dream eyes
tab(4); pick(50, 10)    -- overalls
tab(3); pick(10, 5)     -- underbelly
tab(8); pick(30, 30)    -- sclera
tab(9); pick(35, 35)    -- mouth
tab(5); pick(45, 25)    -- tongue
C.draw('ui')
local st = H.store['colour_picker_slot2.json'].colours
assert(st.eyes and st.deyes and st.overalls and st.belly and st.sclera and st.mouth and st.tongue, 'colours not stored')
print('stored parts ok', st.overalls[1], st.belly[1])
game.event.key('escape')
-- reset the eyes
game.event.key('f7'); tab(6)
G.mouse.x, G.mouse.y = px+256-100+5, py+148-18+3
game.event.mouse('pressed',0,0,1)
assert(H.store['colour_picker_slot2.json'].colours.eyes == nil, 'reset failed')
game.event.key('f7')
print('colour ok')

----------------------------------------------------------------
local S = loadMod('' .. MODS .. '/MudcowRenovation/mod.lua','mods/MudcowRenovation')
G.dictionary.decor2 = { oid='decor2', name='small_crate', decor=true, variants=2 }
G.dictionary.shovel1 = { oid='shovel1', category='tools' }
tn.class.sprite:new('sp_decor2','x',0,0,16,20,1)
tn.mouse = { rx=0, ry=0 }
tn.internals.activeobjs = {}
G.ui = nil
game.ui.checkTool = function(def, tool) if not def or not def.tools then return false end for _,t in ipairs(def.tools) do if t==tool then return true end end return false end
-- old spade left in world gets cleaned
local old = H.mkobj('item', 1,1); old.props.item='mb_spade'
G.player.menu = { slots = {} }
S.start()
assert(old.destroyed, 'old spade not removed')
local used = 0
hand.props.item = 'hammer_prop'; hand.call = function(self, n) if n=='use' then used=used+1 end end
local crate = H.mkobj('decor2', 64, 64); crate.bbox={l=0,t=0,w=16,h=20}; crate.depth=64; crate.disabled=true; crate.props.decor=true
local solid = H.mkobj('solid', 60, 60); solid.bbox={l=0,t=0,w=16,h=16}
local door = H.mkobj('door1', 64, 64); door.bbox={l=0,t=0,w=16,h=20}
tn.internals.activeobjs = { crate, solid, door }
G.highlighted_obj = solid   -- game hovers the invisible collision object
tn.mouse.rx, tn.mouse.ry = 70, 70
game.event.mouse('pressed',0,0,1)
assert(crate.destroyed, 'crate not dug'); assert(not door.destroyed); assert(not solid.destroyed)
assert(used==1, 'durability not used')
assert(G.locale.decor2_name=='Small crate', G.locale.decor2_name)
-- vanilla shovel can no longer dig props
local crate3 = H.mkobj('decor2', 64, 64); crate3.bbox={l=0,t=0,w=16,h=20}; crate3.disabled=true; crate3.props.decor=true
tn.internals.activeobjs = { crate3 }; G.highlighted_obj=nil
hand.props.item = 'shovel1'; game.event.mouse('pressed',0,0,1)
assert(not crate3.destroyed, 'vanilla shovel dug a prop')
-- prop shovel can't dig non-plant, prop hammer can't dig plants
hand.props.item = 'shovel_prop'; game.event.mouse('pressed',0,0,1)
assert(not crate3.destroyed, 'prop shovel dug a crate')
local tuft = H.mkobj('plants3', 64, 64); tuft.bbox={l=0,t=0,w=14,h=14}; tuft.disabled=true; tuft.props.decor=true
tn.internals.activeobjs = { tuft }
hand.props.item = 'hammer_prop'; game.event.mouse('pressed',0,0,1)
assert(not tuft.destroyed, 'prop hammer dug a plant')
hand.props.item = 'shovel_prop'; game.event.mouse('pressed',0,0,1)
assert(tuft.destroyed, 'prop shovel failed on plant')
-- vanilla shovel target passes through
local sap = H.mkobj('weed1', 1,1); G.dictionary.weed1={oid='weed1',category='nature',tools={'mouse','shovel'},revert='acorn5'}
G.highlighted_obj = sap; tn.internals.activeobjs = { sap }; sap.bbox={l=0,t=0,w=16,h=16}; tn.mouse.rx, tn.mouse.ry = 5,5
local n0=#mouselog
game.event.mouse('pressed',0,0,1)
assert(not sap.destroyed and #mouselog==n0+1, 'vanilla shovel not passed through')
-- reload: map crate comes back, removed again
local crate2 = H.mkobj('decor2', 64, 64)
S.start()
assert(crate2.destroyed,'map crate came back')
-- owned flooring with the prop hammer
local tiles = {}
local function tm() return { getval=function(self,x,y) return tiles[self.n..x..','..y] or 1 end, draw=function(self,x,y,v) tiles[self.n..x..','..y]=v end } end
G.tilesets = { floor0_col=tm(), floor1_col=tm(), floor=tm(), floor2=tm() }
for k,v in pairs(G.tilesets) do v.n=k end
tiles['floor0_col3,4']=11; tiles['floor3,4']=9
G.camera = { draw_x=0, draw_y=0 }; G.mouse.x, G.mouse.y = 3*16+4, 4*16+4
G.highlighted_floor = 'floor12'; G.dictionary.floor12 = { oid='floor12', floor=true, revert='floor11' }
game.collision = { updateTile=function() end }
G.highlighted_obj = nil; tn.internals.activeobjs = {}
hand.props.item = 'hammer_prop'; game.event.mouse('pressed',0,0,1)
assert(tiles['floor3,4']==1 and tiles['floor0_col3,4']==1, 'owned floor not removed')
local got=false for _,o in pairs(tn.internals.objs) do if o.oid=='item' and o.props.item=='floor11' then got=true end end
assert(got,'no floor11 dropped')
tiles['floor0_col3,4']=11  -- map reload restores the marker
S.start()
assert(tiles['floor0_col3,4']==1,'marker not cleared on load')
S.save(); S.tick()
print('shovel ok')
