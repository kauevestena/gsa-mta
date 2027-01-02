local path=assert(arg[1])
local handlers,actors,requests={}, {}, {}
localPlayer={dimension=4,interior=0}
resourceRoot={};root={}
local fail_dimension=false
function addEvent(name,remote)assert(name=='gsa:spotterVisualSites' and remote)end
function addEventHandler(event,element,fn)handlers[event]=fn end
function isElement(el)return type(el)=='table' and not el.destroyed end
function getElementDimension(el)return el.dimension end
function getElementInterior(el)return el.interior end
function createPed(model,x,y,z,rotation)
    assert((model==7 or model==14) and rotation==180)
    local actor={model=model,x=x,y=y,z=z}
    actors[#actors+1]=actor
    return actor
end
function destroyElement(el)el.destroyed=true;return true end
function setElementInterior(el,v)el.interior=v;return true end
function setElementDimension(el,v)el.dimension=v;return not fail_dimension end
function setElementFrozen(el,v)el.frozen=v;return true end
function setElementCollisionsEnabled(el,v)el.collisions=v;return true end
local timer
function isTimer(t)return t~=nil and t.active end
function setTimer(fn,ms,n)assert(ms==1100 and n==1);timer={fn=fn,active=true};return timer end
function killTimer(t)t.active=false end
function triggerServerEvent(name,origin)
    assert(name=='gsa:spotterVisualRequest' and origin==resourceRoot)
    requests[#requests+1]=name
end
dofile(path..'/client/story_spotter_visual.lua')
handlers.onClientResourceStart()
assert(#requests==1)
local function push(value,origin)
    source=origin or resourceRoot;handlers['gsa:spotterVisualSites'](value);source=nil
end
local sites={active=true,dimension=4,sites={
    {id='spotter_commerce_west',position={138,209.6,3}},
    {id='spotter_commerce_mid',position={232,209.6,3}}
}}
push(sites,{foreign=true});assert(#actors==0)
push(sites);assert(#actors==2 and actors[1].model==7 and actors[2].model==14)
for _,a in ipairs(actors) do assert(a.dimension==4 and a.interior==0 and a.frozen and a.collisions==false)end
assert(actors[1].x==138 and actors[2].x==232)
push({active=true,dimension=5,sites=sites.sites});assert(actors[1].destroyed and actors[2].destroyed and #actors==2)
push(sites);assert(#actors==4)
handlers.onClientElementDimensionChange();assert(actors[3].destroyed and actors[4].destroyed and timer.active)
timer.fn();assert(#requests==2)
push(sites);assert(#actors==6)
push({active=false});assert(actors[5].destroyed and actors[6].destroyed)
fail_dimension=true;push(sites);assert(#actors==7 and actors[7].destroyed)
fail_dimension=false
push({active=true,dimension=4,sites={{id='spotter_commerce_west',position={0,0,0}},{id='spotter_commerce_west',position={0,0,0}}}})
assert(#actors==7)
push(sites);assert(#actors==9)
handlers.onClientPlayerVehicleEnter();assert(actors[8].destroyed and actors[9].destroyed)
print('GSA_MTA_PRIVATE_SPOTTER_CLIENT_ACTORS_PASS 2')
