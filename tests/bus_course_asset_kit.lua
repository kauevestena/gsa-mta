-- Mock native client API only; no GTA/MTA render, stream or physics claim.
local kit=assert(arg[1])
local calls,events,elements,models={},{},{},{}
local fail_at,fail_count,dim,interior,player_position=nil,0,71,0,{10,150,400}
local vehicle,driver,vehicle_dim,vehicle_interior,vehicle_position=nil,nil,71,0,{10,150,400}
root,localPlayer,resourceRoot={},{},{}
local function call(name)
    calls[#calls+1]=name
    if name==fail_at then fail_count=fail_count-1;return fail_count~=0 end
    return true
end
local function ele(kind)
    local e={kind=kind};elements[#elements+1]=e;return e
end
function isElement(e)return type(e)=='table' and e.kind and not e.dead end
function getElementDimension(e)if e==vehicle then return vehicle_dim end;assert(e==localPlayer);return dim end
function getElementInterior(e)if e==vehicle then return vehicle_interior end;assert(e==localPlayer);return interior end
function getElementPosition(e)if e==vehicle then return (table.unpack or unpack)(vehicle_position) end;assert(e==localPlayer);return (table.unpack or unpack)(player_position) end
function getPedOccupiedVehicle(e)assert(e==localPlayer);return vehicle end
function getVehicleOccupant(e,seat)assert(e==vehicle and seat==0);return driver end
function destroyElement(e)assert(isElement(e));e.dead=true;call('destroy_'..e.kind);return true end
function engineRequestModel(kind)assert(kind=='object');if not call('request') then return false end
    local id=34500+#elements+1;models[id]=true;return id end
function engineFreeModel(id)
    assert(models[id]);for _,e in ipairs(elements) do assert(e.kind~='object' or e.model~=id or e.dead) end
    models[id]=nil;return call('free')
end
function engineLoadCOL(p)assert(p:find('assets/gsa_bus_',1,true) and p:match('%.col$'));return call('load_col') and ele('col') end
function engineReplaceCOL(e,id)assert(isElement(e) and e.kind=='col' and models[id]);return call('replace_col') end
function engineLoadDFF(p)assert(p:find('assets/gsa_bus_',1,true) and p:match('%.dff$'));return call('load_dff') and ele('dff') end
function engineReplaceModel(e,id)assert(isElement(e) and e.kind=='dff' and models[id]);return call('replace_dff') end
function engineSetModelLODDistance(id,n)assert(models[id] and (n==100 or n==185));return call('lod') end
function createObject(id,x,y,z,rx,ry,rz)
    assert(models[id] and rx==0 and ry==0)
    if not call('create') then return false end
    local e=ele('object');e.model=id;e.pos={x,y,z};e.rot=rz;return e
end
function setElementDimension(e,d)assert(e.kind=='object' and d==dim and d>0);e.dimension=d;return call('dimension') end
function setElementFrozen(e,b)assert(e.kind=='object' and b);return call('freeze') end
function addEventHandler(n,e,f)events[n]={target=e,fn=f} end
local function clean()
    for _,e in ipairs(elements) do assert(e.dead) end
    assert(not next(models))
end
dofile(kit..'/client.lua')
assert(#calls==0)
local c,p,w={10,20,400},{10,250,400},{240,20,400}
for _,g in ipairs({{c,p,w,0},{c,p,w,72},{c,c,w,71},{c,p,{239,20,400},71},{c,p,{240,21,400},71}}) do
    assert(not mountBusCourse((table.unpack or unpack)(g)))
end
assert(#calls==0)
for _,failure in ipairs({'request','load_col','replace_col','load_dff','replace_dff','lod','create','dimension','freeze'}) do
    fail_at=failure;fail_count=1;assert(not mountBusCourse(c,p,w,71));clean()
end
fail_at="create";fail_count=6;assert(not mountBusCourse(c,p,w,71));clean()
fail_at=nil
local start=#calls
local mounted,token=mountBusCourseCheck(c,p,w,71)
assert(mounted and isElement(token) and not mountBusCourse(c,p,w,71))
local objects={}
for _,e in ipairs(elements) do if e.kind=='object' and not e.dead then objects[#objects+1]=e end end
assert(#objects==8 and token==objects[1])
assert(not unmountBusCourse({}) and select(2,inspectBusCourse('bus_stop_port_01',{}))=='mount_changed')
local expected={{10,135,400},{133,20,400},{16,150,402},{16,190,402},{16,230,402},
 {140,26,402},{180,26,402},{220,26,402}}
for i,e in ipairs(objects) do for j=1,3 do assert(math.abs(e.pos[j]-expected[i][j])<1e-6) end
    assert(e.dimension==71 and math.abs(e.rot)<1e-6)
end
local ordered=table.concat(calls,',',start+1,start+18)
assert(ordered==string.rep('request,load_col,replace_col,load_dff,replace_dff,lod,',2)..'request,load_col,replace_col,load_dff,replace_dff,lod')
local streamed=true;local response={}
function isElementStreamedIn(e)assert(isElement(e));return streamed end
function processLineOfSight(x,y,z,ex,ey,ez,b,v,p,o,d)
    assert(not b and not v and not p and o and not d)
    local r=table.remove(response,1);assert(r)
    if r[1]==false then return false end
    for i,n in ipairs({x,y,z,ex,ey,ez}) do assert(math.abs(n-r[i])<1e-8) end
    return true,r[7],r[8],r[9],r[10]
end
assert(not inspectBusCourse('no'))
streamed=false;assert(select(2,inspectBusCourse('bus_stop_port_01'))=='not_streamed');streamed=true
player_position={10,20,400};assert(select(2,inspectBusCourse('bus_stop_port_01'))=='too_far')
player_position={10,150,400}
response={{10,150,400.75,10,150,399.65,10,150,400,objects[1]},
 {10,150,402,16,150,402,15.6,150,402,objects[3]}}
assert(math.abs(inspectBusCourse('bus_stop_port_01').stop_near_face_offset_m-5.6)<1e-9)
player_position={140,20,400}
response={{140,20,400.75,140,20,399.65,140,20,400,objects[2]},
 {140,20,402,140,26,402,140,25.6,402,objects[6]}}
assert(inspectBusCourse('bus_stop_waterfront_01').deck_up_m==0)
response={{140,20,400.75,140,20,399.65,140,20,400,objects[2]},
 {140,20,402,140,26,402,140,25.62,402,objects[6]}}
assert(math.abs(inspectBusCourse('bus_stop_waterfront_01').stop_near_face_offset_m-5.62)<1e-9)
assert(select(2,inspectBusCourseJoin(token))=='too_far')
player_position={10,20,400}
assert(select(2,inspectBusCourseJoin({}))=='mount_changed')
local function seam(joinObject)
    return {{10,20,400.75,10,20,399.65,10,20,400,objects[1]},
 {17.95,20,400.75,17.95,20,399.65,17.95,20,400.004,objects[1]},
 {18,20,400.75,18,20,399.65,18,20,400,joinObject},
 {18.05,20,400.75,18.05,20,399.65,18.05,20,399.994,objects[2]}}
end
response=seam(objects[1]);local rows=assert(inspectBusCourseJoin(token))
assert(#rows==4 and rows[1].id=='corner' and rows[3].id=='join')
assert(math.abs(rows[2].deck_up_m-.004)<1e-8 and math.abs(rows[4].deck_up_m+.006)<1e-8)
response=seam(objects[2]);assert(inspectBusCourseJoin(token))
response=seam(objects[3]);assert(select(2,inspectBusCourseJoin(token))=='join_deck_mismatch')
response=seam(objects[2]);response[4][9]=400.02
assert(select(2,inspectBusCourseJoin(token))=='waterfront_side_deck_mismatch')
streamed=false;assert(select(2,inspectBusCourseJoin(token))=='not_streamed');streamed=true
player_position={140,20,400}
response={{140,20,400.75,140,20,399.65,140,20,400,objects[1]}}
assert(select(2,inspectBusCourse('bus_stop_waterfront_01'))=='deck_mismatch')
response={{140,20,400.75,140,20,399.65,140,20,400,objects[2]},
 {140,20,402,140,26,402,140,25.6,402,objects[3]}}
assert(select(2,inspectBusCourse('bus_stop_waterfront_01'))=='stop_mismatch')
events.onClientElementDimensionChange.fn(71,72);clean()
assert(not unmountBusCourse())
local again,new_token=mountBusCourseCheck(c,{240,20,400},{10,-210,400},71)
assert(again and isElement(new_token) and new_token~=token and not unmountBusCourse(token))
assert(select(2,inspectBusCourse('bus_stop_port_01',token))=='mount_changed')
local rotated={}
for _,e in ipairs(elements) do if e.kind=='object' and not e.dead then rotated[#rotated+1]=e end end
assert(#rotated==8 and rotated[1].pos[1]==125 and rotated[1].pos[2]==20 and rotated[2].pos[1]==10 and rotated[2].pos[2]==-103)
assert(math.abs(rotated[1].rot+90)<1e-6)
player_position={140,20,400}
response={{140,20,400.75,140,20,399.65,140,20,400,rotated[1]},
 {140,20,402,140,14,402,140,14.38,402,rotated[3]}}
assert(math.abs(inspectBusCourse('bus_stop_port_01',new_token).stop_near_face_offset_m-5.62)<1e-9)
print('GSA_MTA_BUS_COURSE_JOIN_PROBES_PASS 4 2')
events.onClientResourceStop.fn();clean()
local legacy,extra=mountBusCourse(c,p,w,71)
assert(legacy and extra==nil and unmountBusCourse());clean()

print('GSA_MTA_BUS_COURSE_ASSET_KIT_PASS 3 8')
print('GSA_MTA_BUS_COURSE_MOUNT_IDENTITY_PASS 2')

-- The trusted server must not accept a raw placement that its own native
-- asset kit rejects. Test both entry points with real reference math.
GSA={}
local server=kit..'/../gsa'
dofile(server..'/core/bus_lane.lua')
dofile(server..'/core/bus_lane_adapter.lua')
dofile(server..'/server/bus_route_declaration.lua')
GSA.bus_field_host={}
function addCommandHandler() end
dofile(server..'/server/bus_course_host.lua')
local Course=GSA.bus_course_host
local cases={
    {c,p,w,true}, {c,{240,20,400},{10,-210,400},true},
    {c,{10,250,400.0005},w,true}, {c,p,{240.0005,20,400},true},
    {c,{10,250,400.005},w,false}, {c,p,{240.005,20,400},false},
    {c,p,{240,20.005,400},false}, {c,p,{240,20,400.005},false},
    {c,{10,250.001,400},{240.001,20,400},false},
    {c,{240,20,400},{10,-209.995,400},false}
}
for i,row in ipairs(cases) do
    local handle=Course.configure(71,row[1],row[2],row[3])
    local mounted,identity=mountBusCourseCheck(row[1],row[2],row[3],71)
    assert((handle~=nil)==row[4], 'server placement case '..i)
    assert((mounted==true)==row[4], 'client placement case '..i)
    if mounted then assert(unmountBusCourse(identity));assert(Course.unconfigure(handle)) end
    clean()
end
print('GSA_MTA_BUS_COURSE_FRAME_PARITY_PASS 10')

-- Actual fixture geometry read from the local driver, with all original
-- inclusive rectangular lane probes, including heights and end corners.
local probes={{0,0,0},{2.25,150,0},{2.251,150,0},{130,-2.25,0},
    {130,-2.251,0},{-2.25,232.25,0},{0,232.251,0},{232.25,-2.25,0},
    {2.251,2.251,0},{0,150,30},{6,130,2},{130,6,2}}
for _,rotated in ipairs({false,true}) do
    local pp=rotated and {240,20,400} or p
    local ww=rotated and {10,-210,400} or w
    local ok,token=mountBusCourseCheck(c,pp,ww,71);assert(ok)
    vehicle=nil;assert(select(2,inspectBusCourseLane(token))=='driver_required')
    vehicle={kind='vehicle'};driver={};assert(select(2,inspectBusCourseLane(token))=='driver_required')
    driver=localPlayer;vehicle_dim=72;assert(select(2,inspectBusCourseLane(token))=='driver_required')
    vehicle_dim=71;vehicle_interior=1;assert(select(2,inspectBusCourseLane(token))=='driver_required');vehicle_interior=0
    assert(select(2,inspectBusCourseLane({}))=='mount_changed')
    for _,probe in ipairs(probes) do
        local e,n,u=probe[1],probe[2],probe[3]
        vehicle_position=rotated and {c[1]+n,c[2]-e,c[3]+u} or {c[1]+e,c[2]+n,c[3]+u}
        local row=assert(inspectBusCourseLane(token))
        local ref={500900+e,7400900+n,100+u}
        for i=1,3 do assert(math.abs(row.reference_enu_m[i]-ref[i])<1e-8) end
        assert(row.in_lane==GSA.bus_lane.contains(ref) and row.source=='local_driver_position_not_capture')
    end
    vehicle_position={0/0,100,400};assert(select(2,inspectBusCourseLane(token))=='invalid_vehicle_position')
    vehicle=nil;assert(unmountBusCourse(token));clean()
end
print('GSA_MTA_BUS_COURSE_NATIVE_LANE_PASS 24')
