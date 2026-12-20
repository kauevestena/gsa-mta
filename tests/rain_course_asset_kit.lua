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
    assert(path=='assets/gsa_rain_course.col')
    return rec('load_col') and new('col')
end
function engineReplaceCOL(el,id)
    assert(isElement(el) and el.kind=='col' and id==34501)
    return rec('replace_col')
end
function engineLoadDFF(path)
    assert(path=='assets/gsa_rain_course.dff')
    return rec('load_dff') and new('dff')
end
function engineReplaceModel(el,id)
    assert(isElement(el) and el.kind=='dff' and id==34501)
    return rec('replace_dff')
end
function engineSetModelLODDistance(id,distance)
    assert(id==34501 and distance>=165)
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
local w,e,n={10,20,400},{10,320,400},{6,20,400}
for _,test in ipairs({
    {w,e,n,0}, {w,e,n,72}, {w,e,n,71.5}, {w,w,n,71},
    {w,e,{14,20,400},71}, {w,{10,319,400},n,71},
    {w,{10,320,400.1},n,71}, {w,e,{6,20,399},71},
    {{math.huge,20,400},e,n,71}, {w,e,{0/0,20,400},71},
}) do
    assert(not mountRainCourse((table.unpack or unpack)(test)))
end
interior=1
assert(not mountRainCourse(w,e,n,dimension))
interior=0
assert(#calls==0,'invalid input must not touch game state')
local function exact(v,expected) assert(math.abs(v-expected)<1e-8) end
local a=assert(mountRainCourse(w,e,n,dimension))
exact(a.position[1],10);exact(a.position[2],170);exact(a.position[3],400);exact(a.rotation,90)
assert(a.dimension==71 and not mountRainCourse(w,e,n,dimension))
assert(table.concat(calls,',')=='request,load_col,replace_col,load_dff,replace_dff,lod,create,dimension,freeze')
local position,streamed,responses,casts={9,70,401},true,{},0
function getElementPosition(el)
    assert(el==localPlayer)
    return (table.unpack or unpack)(position)
end
function isElementStreamedIn(el) assert(el==a);return streamed end
function processLineOfSight(x,y,z,tx,ty,tz,b,v,p,o,d)
    assert(x==tx and y==ty and z==400.75 and tz==399.65)
    assert(not b and not v and not p and o and not d)
    casts=casts+1
    local q=assert(table.remove(responses,1),'unexpected collision query')
    exact(x,q[1]);exact(y,q[2])
    if q[3]==false then return false end
    return true,x,y,q[3],q[4] or a
end
local function reject(section,reason)
    local report,why=inspectRainCourse(section)
    assert(not report and why==reason, tostring(why))
end
reject('no','unknown_section')
position={10,20,401}
reject('west','too_far')
position={9,70,401}
streamed=false;reject('west','not_streamed');streamed=true
dimension=72;reject('west','outside_course');dimension=71
interior=1;reject('west','outside_course');interior=0
assert(casts==0)
for _,t in ipairs({{'west',70,0.04},{'middle',170,0.08},{'east',270,0.12}}) do
    position={9,t[2],401}
    responses={{10,t[2],400+t[3]}, {8,t[2],400}}
    local report=assert(inspectRainCourse(t[1]))
    exact(report.surface_up_m,t[3]);exact(report.adjacent_deck_up_m,0)
    assert(not report.verified_outside_end)
end
for _,t in ipairs({{'west_end',5.1,4.9},{'east_end',334.9,335.1}}) do
    position={10,t[2],401}
    responses={{10,t[2],400}, {10,t[3],false}}
    local report=assert(inspectRainCourse(t[1]))
    exact(report.surface_up_m,0);assert(report.verified_outside_end and report.adjacent_deck_up_m==nil)
end
position={9,70,401}
responses={{10,70,false}};reject('west','missing_surface')
responses={{10,70,400.04,{foreign=true}}};reject('west','wrong_surface')
responses={{10,70,400.02}};reject('west','height_mismatch')
responses={{10,70,400.04},{8,70,400.04}};reject('west','height_mismatch')
position={10,334.9,401}
responses={{10,334.9,400},{10,335.1,400}}
reject('east_end','unexpected_surface')
print('GSA_MTA_RAIN_COURSE_CLIENT_INSPECTION_PASS')
assert(handlers.onClientElementDimensionChange.callback())
assert(a.destroyed and not allocated and not unmountRainCourse())
reject('west','not_mounted')
local b=assert(mountRainCourse(w,{-290,20,400},{10,16,400},dimension))
exact(b.position[1],-140);exact(b.position[2],20);exact(math.abs(b.rotation),180)
assert(handlers.onClientResourceStop.callback())
for _,failure in ipairs({'request','load_col','replace_col','load_dff','replace_dff','lod','create','dimension','freeze'}) do
    calls,objects,invalid={}, {}, failure
    local out,reason=mountRainCourse(w,e,n,dimension)
    assert(not out and reason and not allocated and not unmountRainCourse())
    for _,el in ipairs(objects) do assert(el.destroyed,'asset leaked after '..failure) end
end
invalid=nil
local c=assert(mountRainCourse(w,{310,20,400},{10,24,400},dimension))
assert(handlers.onClientElementInteriorChange.callback() and c.destroyed and not allocated)
print('GSA_MTA_RAIN_COURSE_CLIENT_LIFECYCLE_PASS')
