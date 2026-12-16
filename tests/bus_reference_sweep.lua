local dir=assert(arg[1],'resource path required')
for _,name in ipairs({'codec','science','camera','panoramic_visibility','panoramic_quality','bus_lane','bus_reference_sweep'}) do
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

