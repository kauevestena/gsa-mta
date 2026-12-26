local dir=assert(arg[1],'resource path required')
for _,name in ipairs({'codec','science','camera','panoramic_visibility','panoramic_quality','bus_lane','bus_course_occlusion','bus_reference_sweep','bus_inventory'}) do
    dofile(dir..'/core/'..name..'.lua')
end
local Lane,R=GSA.bus_lane,GSA.bus_reference_sweep
local h=math.sqrt(0.5)
local port={0,0,-h,h}
local waterfront={0,0,0,1}
local snapshots={
    {500900,7401030,port,'bus_stop_port_01'},
    {500900,7401070,port,'bus_stop_port_02'},
    {500900,7401110,port,'bus_stop_port_03'},
    {501030,7400900,waterfront,'bus_stop_waterfront_01'},
    {501070,7400900,waterfront,'bus_stop_waterfront_02'},
    {501110,7400900,waterfront,'bus_stop_waterfront_03'}
}
local function clear() return false end
local function poses(row)
    local a={time_s=86400+36000,position_enu_m={row[1],row[2],100},
        body_to_map_xyzw=row[3],velocity_enu_mps={0,0,0}}
    return a,{position_enu_m={row[1]+0.7,row[2]-0.5,101},body_to_map_xyzw=waterfront}
end
local function hits(output)
    local ids={}
    for i,face in ipairs(output.faces) do
        assert(face.true_start==nil and face.true_exposure_end==nil and face.valid==nil and face.capture_id==nil)
        for _,f in ipairs(face.features) do
            assert(f.center_enu_m==nil and f.depth==nil and not f.requires_privacy_review)
            ids[#ids+1]={i,f.target_id}
        end
    end
    return ids
end
local list=Lane.reference_stops()
list[1].center_enu_m[1]=0
assert(Lane.reference_stops()[1].center_enu_m[1]==500906)
for _,row in ipairs(snapshots) do
    local physical,nav=poses(row)
    local out=assert(R.observe('car',physical,nav,clear))
    assert(out.source=='original_reference_simulation' and out.second_of_day==36000 and #out.faces==6)
    assert(out.valid==nil and out.quality==nil and out.completed==nil and out.payout==nil)
    assert(out.estimated_body_pose.position_enu_m[1]==nav.position_enu_m[1])
    assert(out.faces[4].technical_quality==nil)
    local got=hits(out)
    assert(#got==1 and got[1][1]==4 and got[1][2]==row[4],'stop assigned to wrong panorama face')
end
local physical,nav=poses(snapshots[2])
local tested=0
local function barrier(origin,ray)
    local delta=ray[1]-origin[1]
    if delta==0 then return false end
    local t=(500903-origin[1])/delta
    if t<=0 or t>=1 then return false end
    local east_wall_n=origin[2]+t*(ray[2]-origin[2])
    if math.abs(east_wall_n-7401070)<=0.8 then tested=tested+1;return true end
    return false
end
assert(#hits(assert(R.observe('car',physical,nav,barrier)))==0 and tested>=5)
local previous=assert(R.observe('car',physical,nav,clear))
nav.position_enu_m[1]=nav.position_enu_m[1]+5
local changed=assert(R.observe('car',physical,nav,clear))
assert(changed.estimated_body_pose.position_enu_m[1]-previous.estimated_body_pose.position_enu_m[1]==5)
assert(GSA.codec.encode(changed.faces)==GSA.codec.encode(previous.faces))
local bad,why=R.observe('car',physical,nav)
assert(not bad and why=='missing_visibility_adapter')
physical.time_s=86400+57600
bad,why=R.observe('car',physical,nav,clear)
assert(not bad and why=='survey_window_closed')
physical.time_s=86400+36000
physical.position_enu_m[1]=500903
bad,why=R.observe('car',physical,nav,clear)
assert(not bad and why=='use_bus_lane')
print('GSA_MTA_BUS_REFERENCE_SWEEP_PASS: six stops on original faces, blocked-ray recollection and no truth or settlement')
-- Reconcile every owned static solid against the shipped course asset
-- manifest; lane paint is not collision and never blocks a ray.
local file=assert(io.open(dir..'/../gsa_bus_course/assets/course-layout.json','rb'))
local layout=GSA.codec.decode(file:read('*a'));file:close()
local declared={}
for _,key in ipairs({'gsa_bus_port','gsa_bus_waterfront'}) do
    for _,b in ipairs(layout.models[key].boxes) do
        if b.solid then declared[b.id]={low=b.min_m,high=b.max_m} end
    end
end
for _,stop in ipairs(layout.stops) do
    for _,b in ipairs(layout.models.gsa_bus_stop.boxes) do
        assert(b.solid)
        local low,high={},{}
        for i=1,3 do low[i]=b.min_m[i]+stop.center_m[i];high[i]=b.max_m[i]+stop.center_m[i] end
        local id=stop.id..(b.id=='stop_panel' and ':panel' or ':support')
        declared[id]={low=low,high=high}
    end
end
local solids=GSA.bus_course_occlusion.solids()
assert(#solids==14)
for _,solid in ipairs(solids) do
    assert(declared[solid.id] and GSA.codec.encode(declared[solid.id].low)==GSA.codec.encode(solid.low)
        and GSA.codec.encode(declared[solid.id].high)==GSA.codec.encode(solid.high))
    declared[solid.id]=nil
end
assert(next(declared)==nil)
local modeled=GSA.bus_course_occlusion.adapter()
local port1,port2='bus_stop_port_01','bus_stop_port_02'
assert(modeled({500900,7401070,101.75},{500906,7401070,102},port2)==false)
assert(modeled({500906,7401000,102},{500906,7401070,102},port2)==true)
assert(modeled({500906,7401000,102},{500906,7401030,102},port1)==false)
assert(modeled({500900,7401070,100.7},{500906.1,7401070,100.7},port2)==true)
assert(modeled({500900,7401000,-1},{500900,7401000,101},port1)==true)
assert(modeled({500908,7401000,101},{500908,7401000,-1},port1)==true)
assert(modeled({0/0,0,0},{1,2,3},port1)==nil and modeled({1,2,3},{1,2,3},port1)==false
    and modeled({1,2,3},{2,3,4},'unknown')==nil)
solids[1].low[1]=999999
assert(modeled({500900,7401000,-1},{500900,7401000,101},port1)==true)
print('GSA_MTA_BUS_STATIC_COURSE_OCCLUSION_PASS 14 10')
-- First-hit target and endpoint-margin behavior follows the original
-- city callback. 9/11 mm brackets avoid an exact floating-point tie.
assert(modeled({500906,7401020,102},{500906,7401029.609,102},port2)==false)
assert(modeled({500906,7401020,102},{500906,7401029.611,102},port2)==true)
assert(modeled({500900,7401000,99.9},{500900,7401000,99.90005},port1)==false)
assert(modeled({500906,7401000,102},{500906,7401070,102},port1)==false)
print('GSA_MTA_BUS_CITY_OCCLUSION_MARGIN_PASS 4')

-- The separate source-pinned dynamic exercise never creates an actor.
local dynamic=GSA.bus_course_occlusion.dynamic_reference
local fixture=assert(io.open(dir..'/../../tests/fixtures/original-city-dynamic-occlusion.json','rb'))
local prepared=GSA.codec.decode(fixture:read('*a'));fixture:close()
assert(prepared.source.original_revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(prepared.source.adapter.blob=='6ef3d9ba2f79de51e7251a9f55fafad3563c73f2')
assert(prepared.source.ray_box.blob=='2ab490d49625c645aa7c3e0a3e42d9f53468df3a')
local blocked=0
for _,c in ipairs(prepared.cases) do
    local marathon=c.active_marathon_center_enu_m
    if marathon==GSA.codec.null then marathon=nil end
    local before=GSA.codec.encode(c)
    local actual=dynamic(c.origin_enu_m,c.endpoint_enu_m,c.commerce_car_positions_enu_m,marathon)
    assert(actual==c.expected_occluded,c.id)
    assert(GSA.codec.encode(c)==before)
    if actual then blocked=blocked+1 end
end
assert(#prepared.cases==16 and blocked==8)
assert(dynamic({0/0,0,0},{1,2,3},{})==nil)
assert(dynamic({0,0,0},{1,2,3},{{1,math.huge,3}})==nil)
assert(dynamic({0,0,0},{1,2,3},{bad={0,0,0}})==nil)
assert(dynamic({0,0,0},{1,2,3},{},{0,0})==nil)
assert(dynamic({0,0,0},{1,2,3},GSA.codec.null)==nil)
assert(modeled({500900,7401070,101.75},{500906,7401070,102},port2)==false)
print('GSA_MTA_BUS_DYNAMIC_OCCLUSION_REFERENCE_PASS 16 8 5')



local Quality=GSA.panoramic_quality
local function environment(sun,clipping,obstruction)
    return {sun_angle_rad=math.rad(sun),base_clipping_fraction=clipping,lens_obstruction_fraction=obstruction}
end
local at_limits=assert(Quality.daylight(3,1,environment(10,0.20,0.20)))
assert(at_limits.passed and at_limits.clipping_fraction==0.20 and at_limits.noise_sigma_px==0.5)
assert(Quality.daylight(3.000001,1,environment(90,0.02,0)).motion_blur_exceeded)
assert(Quality.daylight(0,1,environment(90,0.02,0.200001)).lens_obstruction_exceeded)
assert(Quality.daylight(0,1,environment(90,0.200001,0)).clipping_exceeded)
assert(Quality.daylight(0,0,environment(90,0.02,0)).insufficient_visible_features)
local glare=assert(Quality.daylight(0,1,environment(5,0.02,0)))
assert(math.abs(glare.clipping_fraction-0.245)<1e-12 and glare.clipping_exceeded and not glare.passed)
assert(Quality.daylight(0,1,environment(0,0.90,0)).clipping_fraction==1)
assert(not Quality.daylight(0/0,1,environment(90,0.02,0)))
assert(not Quality.daylight(math.huge,1,environment(90,0.02,0)))
assert(not Quality.daylight(0,0.5,environment(90,0.02,0)))
assert(not Quality.daylight(0,1,environment(181,0.02,0)))
assert(not Quality.daylight(0,1,environment(90,-0.02,0)))
assert(not Quality.daylight(0,1,environment(90,0.02,1.1)))
physical,nav=poses(snapshots[2])
local faces={}
for _,suffix in ipairs({'front','right','back','left','up','down'}) do
    faces['camera-360-'..suffix]=environment(90,0.02,0)
end
local clean=assert(R.observe('car',physical,nav,clear,faces))
assert(clean.faces[4].technical_quality.passed)
assert(clean.faces[1].technical_quality.insufficient_visible_features)
-- A server adapter may translate coordinates in place or update live weather
-- while resolving the rays. Both operations must leave the committed
-- reference exposure and original quality inputs exact.
local calls=0
local mutating_origin=assert(R.observe('car',physical,nav,function(origin,point)
    calls=calls+1
    origin[1]=0;origin[2]=0;point[1]=0;point[2]=0
    return false
end,faces))
assert(calls>=5 and GSA.codec.encode(mutating_origin)==GSA.codec.encode(clean))
local next_environment=GSA.codec.decode(GSA.codec.encode(faces))
local mutating_weather=assert(R.observe('car',physical,nav,function()
    next_environment['camera-360-left'].lens_obstruction_fraction=1
    next_environment['camera-360-down']=nil
    return false
end,next_environment))
assert(GSA.codec.encode(mutating_weather)==GSA.codec.encode(clean))
assert(next_environment['camera-360-left'].lens_obstruction_fraction==1)
local invalid_environment=GSA.codec.decode(GSA.codec.encode(faces))
invalid_environment['camera-360-down'].sun_angle_rad=-1
assert(select(2,R.observe('car',physical,nav,function()
    error('invalid environment reached scene adapter')
end,invalid_environment))=='invalid_camera_quality_inputs')
print('GSA_MTA_BUS_REFERENCE_EXPOSURE_SNAPSHOT_PASS 3')

faces['camera-360-left']=environment(5,0.02,0)
local backlit=assert(R.observe('car',physical,nav,clear,faces))
assert(#hits(backlit)==1 and not backlit.faces[4].technical_quality.passed)
assert(backlit.faces[4].technical_quality.clipping_exceeded)
assert(GSA.codec.encode(backlit.faces[4].features)==GSA.codec.encode(clean.faces[4].features))
assert(GSA.codec.encode(backlit.faces[1].technical_quality)==GSA.codec.encode(clean.faces[1].technical_quality))
assert(backlit.valid==nil and backlit.payout==nil and backlit.faces[4].privacy_passed==nil)
faces['camera-360-left']=environment(90,0.02,0)
physical.velocity_enu_mps={0,-20,0}
local moving_van=assert(R.observe('van',physical,nav,clear,faces))
local moving_face=moving_van.faces[4]
assert(#hits(moving_van)==1 and moving_face.motion_blur_px>3 and moving_face.motion_blur_px<5.0)
assert(moving_face.technical_quality.motion_blur_exceeded and not moving_face.technical_quality.passed)
assert(not moving_face.technical_quality.clipping_exceeded)

faces['camera-360-down']=nil
local absent,why=R.observe('car',physical,nav,clear,faces)
assert(not absent and why=='invalid_camera_quality_inputs')
print('GSA_MTA_BUS_TECHNICAL_CAMERA_PASS: exact limits, glare, and retained failed face evidence')


-- Derive the reference fraction from acquired synthetic features, not from
-- independently invented capture-valid booleans or prefilled target lists.
faces['camera-360-down']=environment(90,0.02,0)
local sweeps,selected={},{}
for i=1,11 do
    local pos,estimate=poses(snapshots[(i-1)%#snapshots+1])
    pos.time_s=86400+36000+(i-1)*0.5
    faces['camera-360-left']=i<=9 and environment(90,0.02,0) or environment(5,0.02,0)
    local observation=assert(R.observe('car',pos,estimate,clear,faces))
    local id='sweep-'..i
    sweeps[i]={id=id,observation=observation}
    if i<=10 then selected[#selected+1]=id..'/camera-360-left' end
end
selected[#selected+1]='sweep-1/camera-360-left' -- same selected photo twice
selected[#selected+1]='sweep-1/camera-360-front' -- no observed stop
local I=GSA.bus_inventory
local boundary=assert(I.scope_reference(sweeps,selected))
assert(boundary.source=='original_reference_simulation' and #boundary.full_selected_sweep_ids==11)
assert(boundary.valid_face_count==9 and #boundary.fraction_face_ids==10)
assert(boundary.valid_image_fraction==0.9 and boundary.valid_image_fraction_passed)
assert(boundary.intermediate_inventory_passed==nil and boundary.privacy_redacted==nil
    and boundary.format_valid==nil and boundary.payout==nil)
selected[#selected+1]='sweep-11/camera-360-left'
local below=assert(I.scope_reference(sweeps,selected))
assert(below.valid_face_count==9 and #below.fraction_face_ids==11 and #below.full_selected_sweep_ids==12)
assert(not below.valid_image_fraction_passed)
local none=assert(I.scope_reference(sweeps,{'sweep-1/camera-360-front'}))
assert(#none.full_selected_sweep_ids==1 and #none.fraction_face_ids==0 and not none.valid_image_fraction_passed)
local _,unknown=I.scope_reference(sweeps,{'sweep-1/camera-360-blank'})
assert(unknown=='unknown_reference_face')
sweeps[12]=sweeps[1]
local _,duplicate=I.scope_reference(sweeps,selected)
assert(duplicate=='invalid_reference_sweep_id')
sweeps[12]=nil
sweeps[1].observation.faces[4].technical_quality=nil
local _,no_quality=I.scope_reference(sweeps,selected)
assert(no_quality=='missing_reference_technical_quality')
sweeps[1].observation.source='unverified_live'
local _,foreign=I.scope_reference(sweeps,selected)
assert(foreign=='invalid_reference_observation')
print('GSA_MTA_BUS_REFERENCE_FRACTION_PASS: 9/10 passes, 9/11 fails; no approvals issued')

local S,C=GSA.science,GSA.camera
local function norm(v) return math.sqrt(v[1]^2+v[2]^2+v[3]^2) end
local pos1,nav1=poses(snapshots[2])
nav1.position_enu_m={pos1.position_enu_m[1],pos1.position_enu_m[2],pos1.position_enu_m[3]}
nav1.body_to_map_xyzw=pos1.body_to_map_xyzw
local pos2,nav2=poses(snapshots[2])
pos2.time_s=pos1.time_s+3
pos2.position_enu_m[2]=pos2.position_enu_m[2]+4
nav2.position_enu_m={pos2.position_enu_m[1],pos2.position_enu_m[2],pos2.position_enu_m[3]}
nav2.body_to_map_xyzw=pos2.body_to_map_xyzw
local target=snapshots[2][4]
faces['camera-360-left']=environment(90,0.02,0)
local first=assert(R.observe('car',pos1,nav1,clear,faces))
local second=assert(R.observe('car',pos2,nav2,clear,faces))
local a=assert(R.estimated_ray(first,'camera-360-left',target))
local b=assert(R.estimated_ray(second,'camera-360-left',target))
assert(math.abs(norm(S.sub(a.origin,{500900,7401070,101.75})))<1e-8)
local witness=assert(C.triangulate(a,b)) -- Separate conformance witness, not a delivery evaluator.
assert(witness.ray_separation_m<1e-8 and norm(S.sub(witness.enu_m,{500906,7401070,102}))<1e-8)
assert(not C.triangulate(a,a)) -- Same roof origin proves nothing about depth.
local bump={1.0,-0.75,0.3}
nav1.position_enu_m=S.add(nav1.position_enu_m,bump)
nav2.position_enu_m=S.add(nav2.position_enu_m,bump)
local tilted_first=assert(R.observe('car',pos1,nav1,clear,faces))
local tilted_second=assert(R.observe('car',pos2,nav2,clear,faces))
assert(GSA.codec.encode(first.faces)==GSA.codec.encode(tilted_first.faces))
assert(GSA.codec.encode(second.faces)==GSA.codec.encode(tilted_second.faces))
local c=assert(R.estimated_ray(tilted_first,'camera-360-left',target))
local d=assert(R.estimated_ray(tilted_second,'camera-360-left',target))
assert(GSA.codec.encode(a.direction)==GSA.codec.encode(c.direction))
local biased=assert(C.triangulate(c,d))
assert(norm(S.sub(biased.enu_m,S.add(witness.enu_m,bump)))<1e-8)
assert(math.abs(biased.ray_separation_m-witness.ray_separation_m)<1e-8)
local _,no_target=R.estimated_ray(first,'camera-360-left','bus_stop_waterfront_01')
assert(no_target=='reference_target_not_observed')
faces['camera-360-left']=environment(5,0.02,0)
local glare=assert(R.observe('car',pos1,nav1,clear,faces))
local _,rejected=R.estimated_ray(glare,'camera-360-left',target)
assert(#hits(glare)==1 and rejected=='reference_capture_quality_rejected')
tilted_first.estimated_body_pose.body_to_map_xyzw={0,0,0,0}
local _,zero_orientation=R.estimated_ray(tilted_first,'camera-360-left',target)
assert(zero_orientation=='invalid_estimated_reference_pose')
local _,unknown_sensor=R.estimated_ray(first,'camera-360-unknown',target)
assert(unknown_sensor=='unknown_reference_face')
print('GSA_MTA_BUS_ESTIMATED_RAY_PASS: separate estimated origin, exact pixel, and common-bias witness')

-- Scope follows full selected face IDs, not just a target ID or any nearby
-- unselected ray. No fixture approves, delivers or creates protected receipts.
local pair={
    {id='first',observation=first},{id='second',observation=second},
    {id='glare',observation=glare},
}
local f='first/camera-360-left'
local s='second/camera-360-left'
local g='glare/camera-360-left'
local function check(selected,one,two,required_stop)
    return I.reconstruct_reference_pair(pair,selected,one,two,required_stop or target)
end
local function rejected(reason,bad_face,selected,one,two,target_id)
    local result,why,id=check(selected,one,two,target_id)
    assert(not result and why==reason and id==bad_face,tostring(why)..':'..tostring(id))
end
local projected=assert(check({f,f,s},f,s))
assert(projected.source=='original_reference_simulation' and projected.target_id==target)
assert(projected.face_ids[1]==f and projected.face_ids[2]==s)
assert(projected.confirmed==nil and projected.status==nil and projected.receipt==nil)
assert(norm(S.sub(projected.enu_m,witness.enu_m))<1e-8)
assert(math.abs(projected.convergence_rad-witness.convergence_rad)<1e-10)
assert(projected.ray_separation_m<1e-8)
local reverse=assert(check({f,s},s,f))
assert(norm(S.sub(projected.enu_m,reverse.enu_m))<1e-8)
rejected('reference_face_not_selected',nil,{f,f},f,s)
rejected('duplicate_reference_face',nil,{f,f,s},f,f)
rejected('unknown_reference_face',nil,{f,s,'nonexistent/camera-360-left'},f,s)
rejected('unknown_required_stop',nil,{f,s},f,s,'unrelated')
rejected('reference_target_not_observed',f,{f,s},f,s,'bus_stop_waterfront_01')
rejected('reference_capture_quality_rejected',g,{f,g,s},f,g)
local original_time=second.second_of_day
second.second_of_day=16*3600
rejected('invalid_reference_observation',nil,{f,s},f,s)
second.second_of_day=original_time

local same={id='duplicate-view',observation=first}
pair[#pair+1]=same
local same_id='duplicate-view/camera-360-left'
rejected('coincident_views',nil,{f,same_id},f,same_id)
table.remove(pair)

-- Poisoning a truth-looking field must not reveal or improve the output.
first.physical_body_pose={position_enu_m={0,0,0}}
second.physical_body_pose={position_enu_m={-7,-3,110}}
assert(GSA.codec.encode(assert(check({f,s},f,s)))==GSA.codec.encode(projected))
first.physical_body_pose=nil
second.physical_body_pose=nil
print('GSA_MTA_BUS_SELECTED_REFERENCE_PAIR_PASS')

-- Separate shared original-range fixture. A generic camera pair is still
-- eligible without a domain cap; only the reference stop path supplies it.
local range_file=assert(io.open('tests/fixtures/hist-05-stop-ray-range.json','rb'))
local range_fixture=GSA.codec.decode(range_file:read('*a'));range_file:close()
assert(range_fixture.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(range_fixture.max_ray_distance_m==250 and #range_fixture.cases==6)
for _,case in ipairs(range_fixture.cases) do
    local a,b=case.rays[1],case.rays[2]
    local result,reason=C.triangulate(a,b,range_fixture.max_ray_distance_m)
    if case.expected.reason then
        assert(not result and reason==case.expected.reason,case.id)
        if reason=='reference_ray_range_exceeded' then assert(C.triangulate(a,b)) end
    else
        assert(result and norm(S.sub(result.enu_m,case.expected.enu_m))<1e-9,case.id)
        assert(math.abs(result.ray_separation_m-case.expected.ray_separation_m)<1e-9,case.id)
    end
end
assert(select(2,C.triangulate(a,b,0/0))=='invalid_ray_range')
assert(select(2,C.triangulate(a,b,math.huge))=='invalid_ray_range')
assert(select(2,C.triangulate(a,b,0))=='invalid_ray_range')
-- Use actual observed pixel + estimated pose ray generation in the selected
-- reference adapter. Move the second estimated origin, not the scene truth:
-- force one ray to meet at 250.1 m while the second is only 249 m.
local navigation_before=second.estimated_body_pose.position_enu_m
local function arrange(second_m,first_m)
    local meeting=S.add(a.origin,S.scale(a.direction,first_m))
    local desired=S.sub(meeting,S.scale(b.direction,second_m))
    second.estimated_body_pose.position_enu_m=S.add(navigation_before,S.sub(desired,b.origin))
end
local function practice_row(selected)
    local before=GSA.codec.encode(pair)
    local rows=assert(I.practice_geometry_summary(pair,selected))
    assert(#rows==6 and GSA.codec.encode(pair)==before)
    for _,row in ipairs(rows) do
        assert(row.confirmed==nil and row.enu_m==nil and row.receipt==nil)
        if row.id==target then return row end
    end
end
assert(practice_row({f,f,g}).usable_shutters==1)
assert(not practice_row({f,f,g}).example_face_ids)
assert(practice_row({f,s,g}).usable_shutters==2 and practice_row({f,s,g}).example_face_ids)
assert(not I.practice_geometry_summary(pair,{f,'unknown/camera-360-left'}))
arrange(249,250.1)
local long_b=assert(R.estimated_ray(second,'camera-360-left',target))
assert(C.triangulate(a,long_b))
rejected('reference_ray_range_exceeded',nil,{f,s},f,s)
assert(practice_row({f,s}).usable_shutters==2 and not practice_row({f,s}).example_face_ids)
arrange(249,249.9)
assert(check({f,s},f,s))
assert(practice_row({f,s}).example_face_ids)
second.estimated_body_pose.position_enu_m=navigation_before
assert(GSA.codec.encode(assert(check({f,s},f,s)))==GSA.codec.encode(projected))
print('GSA_MTA_BUS_STOP_RAY_RANGE_PASS 6')
