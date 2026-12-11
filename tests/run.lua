local store = _H.store
local function makeEnv(modid)
  local env = {}
  for _, k in ipairs({'pairs','ipairs','tostring','tonumber','type','pcall','error','select','unpack','next','setmetatable','getmetatable','rawget','rawset','string','math','table','tn','game','assert'}) do env[k] = _G[k] end
  env.love = love
  env.print = print
  env.mod = {
    save=function(d,n) store[n]=_H.deep(d) return true end,
    load=function(n) return _H.deep(store[n]) end,
    read=function(id,n) if PYREAD and USE_PYREAD then return PYREAD(id,n) end return nil end,
  }
  return env
end
function loadMod(path, id)
  local f = assert(loadfile(path))
  setfenv(f, makeEnv(id))
  local core = f()
  assert(core.load(id) == true, 'load did not return true')
  return core
end
