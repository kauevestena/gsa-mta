local root = assert(arg[1])
for _, name in ipairs({'codec','science','tunnel_pose','tunnel_slice','tunnel_custody',
    'tunnel_coverage','tunnel_vertical','tunnel_office'}) do
    dofile(root .. '/core/' .. name .. '.lua')
end
local review = GSA.tunnel_office.review_recorded
local north, floor, west = 7401820, 99.575, 500680
local atan2 = math.atan2 or math.atan

local function recorded(tick, e, u, station, portal)
    local function antenna(sign)
        local de = e + sign*.8 - (500660+station*10)
        local dn, du = -3.8, u-99.975
        local function norm(x,y,z) return math.sqrt(x*x+y*y+z*z) end
        return {origin=norm(de,dn,du),east=norm(de-4,dn,du),
            north=norm(de,dn+7.6,du),up=norm(de,dn,du-4)}
    end
    return {tick=tick,time_s=tick/60,profile_id='lidar-l5',rack_calibrated=true,
        mount={lever_arm_body_m={.15,-.12,.2},sensor_to_body_xyzw={0,0,0,1},time_offset_s=0},
        tunnel_ranges={station=station,front=antenna(1),rear=antenna(-1),zupt_portal=portal},
        returns={}}
end

local function measured(slice, at_e, at_u, e, n, u)
    local x,y,z=e-at_e-.15,n-north+.12,u-at_u-.2
    local horizontal=math.sqrt(x*x+y*y)
    local ray={azimuth_rad=atan2(y,x),elevation_rad=atan2(z,horizontal),
        range_m=math.sqrt(horizontal*horizontal+z*z),intensity=.8,number=1,total=1,rain=false}
    slice.returns[#slice.returns+1]=ray
end

local function fixture()
    local west_stop,east_stop=recorded(1,500656,100,0,0),recorded(2,500904,100,24,1)
    measured(west_stop,500656,100,500656,north,floor)
    measured(east_stop,500904,100,500904,north,floor)
    local left,right={west_stop},{east_stop}
    for cell=0,99 do
        local e = west+2*cell+.9
        local s=recorded(cell+10,e,101,math.floor((e-500660)/10),nil)
        for i=1,24 do
            measured(s,e,101,west+2*cell+.05*i,north-1.5,floor)
            measured(s,e,101,west+2*cell+.05*i,north+1.5,floor)
        end
        for p=1,3 do
            local plate=west+({30,100,170})[p]
            if plate==west+2*cell then
                for i=1,5 do measured(s,e,101,plate+.1*i,north+.2,floor+.04*p) end
            end
        end
        local dest=cell<50 and left or right
        dest[#dest+1]=s
    end
    return {machine_protected_batch_ids={'west','east'},manifest_batch_ids={'west','east'},
        artifacts={{id='west',contract='HIST-06',stage='protected',lidar_slices=left},
            {id='east',contract='HIST-06',stage='protected',lidar_slices=right}}}
end

local complete=fixture()
local snapshot=GSA.codec.encode(complete)
local original_reconstruct=GSA.tunnel_slice.reconstruct
local selected_count=0
GSA.tunnel_slice.reconstruct=function(slice)
    selected_count=selected_count+1
    return original_reconstruct(slice)
end
local good=review(complete)
GSA.tunnel_slice.reconstruct=original_reconstruct
assert(selected_count==102,'each selected slice must be reconstructed exactly once')
assert(good.reviewed and good.passes_checks and good.coverage.coverage_fraction==1)
assert(good.custody.portal_stops_passed and good.vertical.absolute_passed and good.vertical.relative_passed)
assert(GSA.codec.encode(complete)==snapshot,'review must not write to the captured view')
local second=review(complete)
assert(GSA.codec.encode(good)==GSA.codec.encode(second),'processing the same raw view must be repeatable')

local pending=fixture()
local west_batch,east_batch=pending.artifacts[1],pending.artifacts[2]
west_batch.lidar_slices[#west_batch.lidar_slices+1]=table.remove(east_batch.lidar_slices,1)
east_batch.stage='offloading'
east_batch.lidar_slices[1].mount=nil -- Pending data must not even enter reconstruction.
local incomplete=review(pending)
assert(incomplete.reviewed and incomplete.custody.portal_stops_passed and not incomplete.passes_checks)
assert(incomplete.coverage.coverage_fraction==.5 and not incomplete.vertical.absolute_passed)
assert(incomplete.coverage.recollection_areas['tunnel_road:c_99_0'])

local forged=fixture()
local stop=forged.artifacts[2].lidar_slices[1]
stop.tunnel_ranges.zupt_portal=nil
stop.zupt_portal=1
forged.previous_review=good
local result=review(forged)
assert(result.coverage.coverage_passed and result.vertical.absolute_passed and not result.passes_checks)
assert(not result.custody.portal_stops_passed and #result.custody.distinct_zupt_portals==1)
stop.tunnel_ranges.zupt_portal=0
assert(not pcall(review,forged),'invalid portal evidence must fail closed')

local no_batch=fixture()
no_batch.manifest_batch_ids={}
assert(not review(no_batch).reviewed)
local uncalibrated=fixture()
for _,batch in ipairs(uncalibrated.artifacts) do
    for _,s in ipairs(batch.lidar_slices) do s.rack_calibrated=false; s.mount=nil end
end
local invalid_format=review(uncalibrated)
assert(invalid_format.reviewed and not invalid_format.custody.format_valid and not invalid_format.passes_checks)

print('PASS HIST-06 recorded Office: one protected view, reconstructed cloud, portal provenance and recollection')
