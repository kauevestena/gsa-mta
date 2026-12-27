-- Mock only client engine calls. This does not claim GTA render/physics.
local kit=assert(arg[1])
local calls,handlers,objects={}, {}, {}
local invalid,dimension,interior,allocated=nil,71,0,false
local vehicle,driver,vdim,vinterior,vposition=nil,nil,71,0,{10,70,401}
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
function getElementDimension(el) if el==vehicle then return vdim end;assert(el==localPlayer);return dimension end
function getElementInterior(el) if el==vehicle then return vinterior end;assert(el==localPlayer);return interior end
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
function getPedOccupiedVehicle(el) assert(el==localPlayer);return vehicle end
function getVehicleOccupant(el,seat) assert(el==vehicle and seat==0);return driver end
function getElementPosition(el)
    if el==vehicle then return (table.unpack or unpack)(vposition) end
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
-- Real local driver center, rotated90° from the reference frame.
-- Exact analytical surface edges are refused rather than rounding a
-- collision into the wrong top surface.
local function drive_reject(reason,token)
    local result,why=inspectRainCourseDriver(token or a);assert(not result and why==reason,tostring(why))
end
drive_reject('driver_required')
vehicle={kind='vehicle'};driver={};drive_reject('driver_required')
driver=localPlayer;vdim=72;drive_reject('driver_required');vdim=71
vinterior=1;drive_reject('driver_required');vinterior=0
drive_reject('mount_changed',{})
streamed=false;drive_reject('not_streamed');streamed=true
for _,row in ipairs({{-8,0,0,'RainSurveyRoad',true},{308,0,0,'RainSurveyRoad',true},
    {50,0,.04,'RainCheckPanel0',true},{150,0,.08,'RainCheckPanel1',true},{250,0,.12,'RainCheckPanel2',true},
    {151.01,-1,0,'RainSurveyRoad',true},{150,3,0,'RainSurveyRoad',false},{-10,0,0,'RainSurveyRoad',false}}) do
    local east,north,top=row[1],row[2],row[3]
    vposition={10-north,20+east,401}
    responses={{vposition[1],vposition[2],400+top+.002}}
    local result=assert(inspectRainCourseDriver(a))
    exact(result.east_offset_m,east);exact(result.north_offset_m,north);exact(result.surface_up_m,top+.002)
    exact(result.expected_up_m,top);exact(result.up_error_m,.002)
    assert(result.surface_id==row[4] and result.in_lane_at_top==row[5] and result.source=='local_driver_surface_not_lidar')
end
for _,row in ipairs({{-15,0},{315,0},{150,6.75},{151,-1}}) do
    vposition={10-row[2],20+row[1],401};drive_reject('near_surface_edge')
end
for _,row in ipairs({{-15.01,0},{315.01,0},{150,6.76}}) do
    vposition={10-row[2],20+row[1],401};drive_reject('outside_paved_course')
end
vposition={10,170,401}
responses={{10,170,false}};drive_reject('missing_surface')
responses={{10,170,400.08,{foreign=true}}};drive_reject('wrong_surface')
responses={{10,170,400.1}};drive_reject('height_mismatch')
vposition={0/0,170,401};drive_reject('invalid_vehicle_position')
vehicle=nil

assert(handlers.onClientElementDimensionChange.callback())
assert(a.destroyed and not allocated and not unmountRainCourse())
reject('west','not_mounted')
local b=assert(mountRainCourse(w,{-290,20,400},{10,16,400},dimension))
exact(b.position[1],-140);exact(b.position[2],20);exact(math.abs(b.rotation),180)
function isElementStreamedIn(el) assert(el==b);return streamed end
vehicle={kind='vehicle'};driver=localPlayer;vposition={-240,20,401}
responses={{-240,20,400.12,b}}
local rotated=assert(inspectRainCourseDriver(b))
exact(rotated.east_offset_m,250);exact(rotated.north_offset_m,0);exact(rotated.expected_up_m,.12)
assert(rotated.surface_id=='RainCheckPanel2' and rotated.in_lane_at_top)
assert(select(2,inspectRainCourseDriver(a))=='mount_changed')
-- Ideal station geometry: half-baseline in the rotated vehicle heading,
-- with original 10 m ties-to-even and authentic local matrix position.
local matrix_forward={-1,0,0}
local offset=0
function getElementMatrix(v,legacy)
    assert(v==vehicle and legacy==false)
    return {{0,-1,0},matrix_forward,{0,0,1},{vposition[1]+offset,vposition[2],vposition[3]}}
end
for _,probe in ipairs({{-8,0},{0,0},{4.99,0},{5,0},{5.01,1},{14.99,1},{15,2},{15.01,2},{285,28},{294.99,29},{295,30},{308,30}}) do
    local e,station=probe[1],probe[2]
    vposition={10-e,20,401}
    responses={{vposition[1],vposition[2],400,b}}
    local row=assert(inspectRainCourseStation(b))
    assert(row.station==station and row.source=='ideal_local_driver_geometry_not_observation' and row.antenna_baseline_m==1.6)
    for i,ranges in ipairs({row.front,row.rear}) do
        local a=e+(i==1 and .8 or -.8)-station*10
        local u=1-(100-99.65)
        exact(ranges.origin,math.sqrt(a*a+3.8^2+u*u))
        exact(ranges.east,math.sqrt((a-4)^2+3.8^2+u*u))
        exact(ranges.north,ranges.origin)
        exact(ranges.up,math.sqrt(a*a+3.8^2+(u-4)^2))
    end
end
vposition={-5,20,401};responses={{-5,20,400,b}};matrix_forward={0,0,1}
assert(select(2,inspectRainCourseStation(b))=='invalid_driver_heading')
matrix_forward={-1,0,0};offset=.05;responses={{-5,20,400,b}}
assert(select(2,inspectRainCourseStation(b))=='driver_pose_changed')
offset=0;matrix_forward={1,0,0};responses={{-5,20,400,b}}
local reverse=assert(inspectRainCourseStation(b))
exact(reverse.front.origin,math.sqrt((15-.8-20)^2+3.8^2+(1-(100-99.65))^2))
-- Compare the private local range-only inversion to the actual canonical
-- server solver using fictional ENU only in this test. No native packet is
-- submitted to it as an observation in gameplay.
dofile(kit..'/../gsa/core/tunnel_pose.lua')
dofile(kit..'/../gsa/core/rain_reference_layout.lua')
dofile(kit..'/../gsa/core/rain_range_replay.lua')
local layout=GSA.rain_reference_layout.read()
local west=layout.centerline[1]
local roundtrips=0
for _,probe in ipairs({{-8,0,1,0},{0,1.5,1,.3},{4.99,-1,1.2,-.8},{5,0,1,0},
    {5.01,0,1,1.1},{14.99,-1.5,.9,2.2},{15,0,1,math.pi},{15.01,1,1,-2.8},
    {285,0,1,0},{294.99,1.5,1,.6},{295,0,1,-1.4},{308,0,1,math.pi}}) do
    local e,n,u,yaw=(table.unpack or unpack)(probe)
    vposition={10-e,20-n,400+u}
    matrix_forward={-math.cos(yaw),-math.sin(yaw),0}
    responses={{vposition[1],vposition[2],400,b}}
    local packet=assert(inspectRainCourseStation(b))
    responses={{vposition[1],vposition[2],400,b}}
    local local_result=assert(inspectRainCourseRoundtrip(b))
    local canonical=GSA.rain_range_replay.solve({corridor='waterfront_rain_avenue',
        station=packet.station,front=packet.front,rear=packet.rear},17)
    assert(local_result.source=='ideal_local_range_roundtrip_not_navigation' and local_result.station==packet.station)
    exact(local_result.east_offset_m,e);exact(local_result.north_offset_m,n);exact(local_result.up_offset_m,u)
    exact(local_result.recovered_baseline_m,1.6)
    exact(math.cos(local_result.heading_rad),math.cos(yaw));exact(math.sin(local_result.heading_rad),math.sin(yaw))
    for index,value in ipairs({local_result.east_offset_m,local_result.north_offset_m,local_result.up_offset_m}) do
        exact(canonical.position_enu_m[index]-west[index],value)
    end
    exact(math.cos(canonical.heading_rad),math.cos(local_result.heading_rad))
    exact(math.sin(canonical.heading_rad),math.sin(local_result.heading_rad))
    roundtrips=roundtrips+1
end
-- Original deterministic perturbation at explicit teaching ticks only.
-- Compare every raw range and recovered relative pose with canonical
-- observation + solve, including station ties, reverse/oblique headings.
local sampled=0
for _,probe in ipairs({{-8,0,1,0,0},{5,0,1,0,17},{15,.45,1.2,-math.pi/2,118},
    {40.3,.9,.3,.2,31},{307.8,-.19,.8,3.12,347},{295,0,1.1,-1.4,1234}}) do
    local e,n,u,yaw,tick=(table.unpack or unpack)(probe)
    vposition={10-e,20-n,400+u};matrix_forward={-math.cos(yaw),-math.sin(yaw),0}
    responses={{vposition[1],vposition[2],400,b}}
    local sample=assert(inspectRainCourseSynthetic(b,tick))
    local raw=assert(GSA.rain_range_replay.observe({west[1]+e,west[2]+n,west[3]+u},yaw,tick))
    assert(sample.source=='synthetic_local_range_practice_not_live_navigation' and sample.teaching_tick==tick
        and sample.station==raw.station)
    for _,side in ipairs({'front','rear'}) do
        for _,key in ipairs({'origin','east','north','up'}) do exact(sample[side][key],raw[side][key]) end
    end
    local recovered=GSA.rain_range_replay.solve(raw,17)
    for i,value in ipairs({sample.east_offset_m,sample.north_offset_m,sample.up_offset_m}) do
        exact(value,recovered.position_enu_m[i]-west[i])
    end
    exact(math.cos(sample.heading_rad),math.cos(recovered.heading_rad))
    exact(math.sin(sample.heading_rad),math.sin(recovered.heading_rad))
    responses={{vposition[1],vposition[2],400,b}}
    local repeat_sample=assert(inspectRainCourseSynthetic(b,tick))
    exact(sample.east_offset_m,repeat_sample.east_offset_m);exact(sample.front.origin,repeat_sample.front.origin)
    sampled=sampled+1
end
for _,probe in ipairs({{140,2.25,.35,.61,203},{-8.25,1.25,1,-.14,210}}) do
    local e,n,u,yaw,tick=(table.unpack or unpack)(probe)
    vposition={10-e,20-n,400+u};matrix_forward={-math.cos(yaw),-math.sin(yaw),0}
    responses={{vposition[1],vposition[2],400,b}}
    assert(select(2,inspectRainCourseSynthetic(b,tick))=='outside_original_range_envelope')
    local raw=assert(GSA.rain_range_replay.observe({west[1]+e,west[2]+n,west[3]+u},yaw,tick))
    assert(not pcall(GSA.rain_range_replay.solve,raw,17))
end
-- The kit's original surface diagnostic also rejects a physically elevated
-- vehicle center before doing a synthetic solution; do not weaken it to
-- manufacture the canonical replay's high-position rejection.
vposition={10-250,20-1.25,400+3.53};matrix_forward={-1,0,0}
assert(select(2,inspectRainCourseSynthetic(b,210))=='invalid_vehicle_position')
for _,tick in ipairs({-1,1.5,2^43,math.huge,0/0,'31'}) do
    assert(select(2,inspectRainCourseSynthetic(b,tick))=='invalid_synthetic_tick')
end
print('GSA_MTA_RAIN_COURSE_SYNTHETIC_RANGE_PASS '..sampled..' 2')
local original_inspection=inspectRainCourseStation
local valid={source='ideal_local_driver_geometry_not_observation',station=0,
    front={origin=4,east=5,north=6,up=7},rear={origin=4,east=5,north=6,up=7}}
inspectRainCourseStation=function() return false,'not_streamed' end
assert(select(2,inspectRainCourseRoundtrip(b))=='not_streamed')
inspectRainCourseStation=function() return valid end
assert(select(2,inspectRainCourseRoundtrip(b))=='inconsistent_ideal_baseline')
valid.front.up=math.huge
assert(select(2,inspectRainCourseRoundtrip(b))=='invalid_ideal_ranges')
valid.station=31
assert(select(2,inspectRainCourseRoundtrip(b))=='invalid_ideal_station')
inspectRainCourseStation=original_inspection
print('GSA_MTA_RAIN_COURSE_IDEAL_ROUNDTRIP_PASS '..roundtrips)
vehicle=nil
print('GSA_MTA_RAIN_COURSE_STATION_IDEAL_PASS 12')
print('GSA_MTA_RAIN_COURSE_DRIVER_SURFACE_PASS 15 2')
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
