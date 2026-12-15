-- minimal fake game + love environment for exercising the mods
local calls = {}
local function rec(name) return function(...) table.insert(calls, name) end end
local store = {}
local files = {}

local function deep(t) if type(t)~='table' then return t end local n={} for k,v in pairs(t) do n[k]=deep(v) end return n end

local function mkImageData(w,h)
  local px = {}
  local d = {}
  function d:getPixel(x,y) local p = px[y*100000+x]; if p then return p[1],p[2],p[3],p[4] end return 0,0,0,0 end
  function d:setPixel(x,y,r,g,b,a) px[y*100000+x]={r,g,b,a} end
  function d:paste(src, dx, dy, sx, sy, sw, sh) table.insert(calls, 'paste:'..sw..'x'..sh) end
  return d
end
local quadMT = {}
quadMT.__index = quadMT
function quadMT:getViewport() return self.x,self.y,self.w,self.h end
local function newQuad(x,y,w,h)
  local u = newproxy(true)
  local mt = getmetatable(u)
  local data = {x=x,y=y,w=w,h=h}
  mt.__index = function(_, k) if k=='getViewport' then return function() return data.x,data.y,data.w,data.h end end return data[k] end
  return u
end

local dream = mkImageData(2048,2048)
-- put an "eye" pixel at 420,1890 in dream sheet
dream:setPixel(420,1890,203/255,219/255,252/255,1)

love = {
  graphics = {
    push=rec('push'), pop=rec('pop'), origin=rec('origin'), setShader=rec('setShader'),
    setBlendMode=rec('setBlendMode'), setPointSize=rec('setPointSize'), setColor=rec('setColor'),
    setCanvas=rec('setCanvas'), points=function(p) table.insert(calls,'points:'..#p) end,
    rectangle=rec('rect'), draw=rec('draw'), newShader=function() return {sendColor=function() end, send=function() end} end,
    newCanvas=function() return {setFilter=function() end, _canvas=true} end,
    newImage=function() return {setFilter=function() end} end,
    readbackTexture=function(c) if c=='DREAM' then return dream end return mkImageData() end,
    newQuad=newQuad,
  },
  image = { newImageData = function(w,h) return mkImageData(w,h) end },
  mouse = { isDown=function(b) return false end },
  keyboard = { isDown=function(k) return k=='x' end },
  math = { random=function(a,b) if b then return a end return 1 end,
    newBezierCurve=function(...) local pts = {...} return { pts = pts, evaluate=function(self, t) return pts[1] + (pts[5]-pts[1])*t, pts[2] + (pts[6]-pts[2])*t end } end },
  timer = { getTime=function() return 1 end },
}

tn = {
  internals = { objs = {}, sprites = {}, textures = {},
    json = { decode=function(s) return {} end, encode=function(t) return 'json' end } },
  class = {}, util = {}, draw = {},
}
tn.util.ternary = function(c,a,b) if c then return a else return b end end
tn.util.RGBToLove = function(c) return {c[1]/255,c[2]/255,c[3]/255,c[4]} end
tn.util.spriteExists = function(id) return tn.internals.sprites[id] ~= nil end
tn.draw.slice=rec('slice'); tn.draw.text=rec('text'); tn.draw.sprite=rec('sprite'); tn.draw.alpha=rec('alpha')
tn.highlighted = {}
tn.mouse = { rx=0, ry=0, down={} }
tn.util.withObjs = function(fn) for _, o in pairs(tn.internals.objs) do fn(o) end end
tn.class.input = {}
tn.class.input.__index = tn.class.input
tn.class.input.held = function(self, key) local m=self.config[key][self.mode]; return m ~= '' and love.keyboard.isDown(m) end
tn.class.texture = { new=function(self,id,path) tn.internals.textures[id]={id=id,image={path=path}} return tn.internals.textures[id] end }
tn.class.sprite = { new=function(self,name,tid,x,y,w,h,frames)
  local s={texture=tn.internals.textures[tid].image,width=w,height=h,frames={}}
  for f=1,(frames or 1) do table.insert(s.frames,newQuad(x+(f-1)*w,y,w,h)) end
  tn.internals.sprites[name]=s return s end }

local nextid=0
local function mkobj(oid,x,y,extra)
  nextid=nextid+1
  local o={id=nextid,oid=oid,x=x,y=y,layer=0,props={},scripts={},destroyed=false,class='OBJ',visible=true}
  function o:destroy() if self.scripts.destroy then self.scripts.destroy(self) end self.destroyed=true tn.internals.objs[self.id]=nil end
  function o:call(name,...) if self.scripts[name] then return self.scripts[name](self,...) end end
  for k,v in pairs(extra or {}) do o[k]=v end
  tn.internals.objs[o.id]=o
  return o
end

game = { g = {}, class = {}, world = {}, event = {}, ui = {} }
-- open ground everywhere (tests set walls / deep water themselves)
game.collision = {
  moveTileX = function(map, inst, vx) return inst.x + vx end,
  moveTileY = function(map, inst, vy) return inst.y + vy end,
  getTile = function() return 'grass' end,
  getFloor = function() return '' end,
  checkIce = function() return 0 end,
}
local G = game.g
G.settings = { file='2', a11y={ remove_rng=false } }
G.locale = { ui_label_key_lshift='LSHIFT' }
G.colors = { player={{79,125,105,1},{66,110,97,1},{45,77,75,1},{66,110,97,1},{45,77,75,1},{204,102,119,1}},
  font_white={233,230,226}, font_lbgrey={132,170,184}, font_temperature={214,121,81} }
G.game_width=640; G.game_height=360; G.game_state='GAME'; G.world='awake'
G.mouse = { x=0, y=0, props={ in_range=true, held=true } }
G.shader_player = { sendColor=function() end }
G.spritesheet_awake='AWAKE'; G.spritesheet_dream='DREAM'
G.spritesheet_texture = { image={sheet=true, replacePixels=function(self, data, sl, mm, x, y) table.insert(calls, 'replacePixels@'..tostring(x)..','..tostring(y)) end}, replace=rec('texreplace') }
G.critters = { total=0 }
G.spawns = {}
G.mushspawns = {}
G.mushroom_total = 2
G.tod='day'
G.dictionary = {
  mushroom1 = { oid='mushroom1', conditions={4,3,'awake','grass','any'} },
  mushroom2 = { oid='mushroom2', conditions={9,9,'dream','grass','any'} },
  critter1 = { oid='critter1' },
  plants3 = { oid='plants3', decor=true },
  tree1 = { oid='tree1', category='nature' },
  tree1_sapling = { oid='tree1_sapling', category='nature', revert='acorn1' },
  door1 = { oid='door1', category='structure' },
  heater = { oid='heater', category='environment', menu={} },
}
tn.internals.textures.x = {id='x', image={sheet=true}}
tn.class.sprite:new('sp_plants3','x',0,0,14,14,1)
tn.class.sprite:new('sp_tree1','x',0,0,15,32,1)
tn.class.sprite:new('sp_player_idle','x',416,1883,16,22,1)
tn.internals.sprites['sp_player_idle'].texture = G.spritesheet_texture.image
tn.class.sprite:new('sp_acorn1_item','x',0,0,16,16,2)
_H = { calls=calls, store=store, mkobj=mkobj, deep=deep }
