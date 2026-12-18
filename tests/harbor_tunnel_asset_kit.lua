-- Mock only client engine calls. This does not claim GTA render/physics.
local kit=assert(arg[1])
local calls,handlers,objects={}, {}, {}
local invalid,dimension,interior,allocated=nil,71,0,false
localPlayer,resourceRoot={},{}
local function rec(s)
    calls[#calls+1]=s
    return s~=invalid
end
local function new(kind)
    local value={kind=kind}
    objects[#objects+1]=value
    return value
end
function getElementDimension(el) assert(el==localPlayer);return dimension end
function getElementInterior(el) assert(el==localPlayer);return interior end
function isElement(el) return type(el)=='table' and el.kind and not el.destroyed end
function destroyElement(el)
    assert(isElement(el))
    el.destroyed=true
    rec('destroy_'..el.kind)
    return true
end
function engineRequestModel(kind)
    assert(kind=='object' and not allocated)
    if not rec('request') then return false end
    allocated=true
    return 34501
end
function engineFreeModel(id)
    assert(id==34501 and allocated)
    for _,el in ipairs(objects) do
        assert(el.kind~='object' or el.destroyed, 'destroy course before freeing model')
    end
    allocated=false
    rec('free')
    return true
end
function engineLoadCOL(path)
    assert(path=='assets/gsa_port_tunnel.col')
    return rec('load_col') and new('col')
end
function engineReplaceCOL(el,id)
    assert(isElement(el) and el.kind=='col' and id==34501)
    return rec('replace_col')
end
function engineLoadDFF(path)
    assert(path=='assets/gsa_port_tunnel.dff')
    return rec('load_dff') and new('dff')
end
function engineReplaceModel(el,id)
    assert(isElement(el) and el.kind=='dff' and id==34501)
    return rec('replace_dff')
end
function engineSetModelLODDistance(id,distance)
    assert(id==34501 and distance>=124)
    return rec('lod')
end
function createObject(id,x,y,z,rx,ry,rz)
    assert(id==34501 and rx==0 and ry==0)
    if not rec('create') then return false end
    local object=new('object')
    object.position={x,y,z}
    object.rotation=rz
    return object
end
function setElementDimension(el,d)
    assert(el.kind=='object' and d==dimension and d~=0)
    el.dimension=d
    return rec('dimension')
end
function setElementFrozen(el,flag)
    assert(el.kind=='object' and flag)
    return rec('freeze')
end
function addEventHandler(name,attached,callback)
    assert(not handlers[name])
    handlers[name]={attached=attached,callback=callback}
end
dofile(kit..'/client.lua')
assert(#calls==0,'starting the optional resource must not create or replace any models')
assert(handlers.onClientResourceStop.attached==resourceRoot)
assert(handlers.onClientElementDimensionChange.attached==localPlayer)
assert(handlers.onClientElementInteriorChange.attached==localPlayer)
for _,test in ipairs({
    {0,0,100,1,0,0}, {0,0,100,0,0,71}, {0,0,100,1,0,72},
    {0,0,100,1,0,71.5}, {0,0,100,math.huge,0,71}, {0,0,100,0/0,0,71},
}) do
    assert(not mountHarborTunnel((table.unpack or unpack)(test)))
end
interior=1
assert(not mountHarborTunnel(0,0,100,1,0,dimension))
interior=0
assert(#calls==0,'invalid input must not touch game state')
local function exact(v,expected) assert(math.abs(v-expected)<1e-8) end
local a=assert(mountHarborTunnel(10,20,400,0,3,dimension))
exact(a.position[1],10);exact(a.position[2],144);exact(a.position[3],400);exact(a.rotation,90)
assert(a.dimension==71 and not mountHarborTunnel(1,2,3,4,5,dimension))
assert(table.concat(calls,',')=='request,load_col,replace_col,load_dff,replace_dff,lod,create,dimension,freeze')
assert(handlers.onClientElementDimensionChange.callback())
assert(a.destroyed and not allocated and not unmountHarborTunnel())
local b=assert(mountHarborTunnel(10,20,400,-3,0,dimension))
exact(b.position[1],-114);exact(b.position[2],20);exact(math.abs(b.rotation),180)
assert(handlers.onClientResourceStop.callback())
for _,failure in ipairs({'request','load_col','replace_col','load_dff','replace_dff','lod','create','dimension','freeze'}) do
    calls,objects,invalid={}, {}, failure
    local out,reason=mountHarborTunnel(10,20,400,0,3,dimension)
    assert(not out and reason and not allocated and not unmountHarborTunnel())
    for _,el in ipairs(objects) do assert(el.destroyed,'asset leaked after '..failure) end
end
invalid=nil
local c=assert(mountHarborTunnel(10,20,400,1,0,dimension))
assert(handlers.onClientElementInteriorChange.callback() and c.destroyed and not allocated)
print('GSA_MTA_HARBOR_TUNNEL_ASSET_LIFECYCLE_PASS')
