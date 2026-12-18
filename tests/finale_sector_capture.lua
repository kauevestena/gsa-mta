local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','tunnel_capture','finale_sector_geometry',
    'finale_sector_range','finale_sector_slice','finale_sector_field','finale_sector_camera','finale_sector_capture'}) do
    dofile(root..'/core/'..name..'.lua')
end
local id='final_sector_old_center'
local G, C, S=GSA.finale_sector_geometry,GSA.finale_sector_capture,GSA.finale_sector_slice
local start=G.anchors(id).start
local at={start[1]+16,start[2],100}
local state={contract='HIST-11',area='sao_datum_final_corridors',product='pavement_profile',mode='van',
    speed_m_s=1,now_s=30,expires_s=30,state='collecting',owned=true,disabled=false,lidar_enabled=true}
local rack={calibrated=true,yaw_error_rad=0}
local dry={lens_obstruction=0,rain_intensity=0,lidar_raining=false}
local function near(a,b) assert(math.abs(a-b)<2e-8,('%s vs %s'):format(a,b)) end
local function ret(range,rain,n,total)
    return {range_m=range,intensity=.25,number=n or 1,total=total or 1,rain=rain or false}
end
local nvis, ncam = 0, 0
local function camera(from,to)
    ncam=ncam+1
    near(to[3],from[3]-2)
    return 100.06,id
end
local function sample(origin,dir,reach,clip,sigma,wet,channel,az,time)
    nvis=nvis+1
    near(origin[1],at[1]); near(origin[2],at[2]); near(origin[3],102.4)
    near(reach,120); near(clip,5); near(sigma,.005); near(time,2)
    assert(not wet and channel==2*math.floor((nvis-1)/8) and az==(nvis-1)%8)
    if nvis==1 then
        -- The known 90-degree downward mount maps (cos(e),0,sin(e)) to
        -- (sin(e),0,-cos(e)) at true yaw zero, before any range solution.
        near(dir[1],math.sin(math.rad(-15))); near(dir[3],-math.cos(math.rad(-15)))
        return {ret(2,false,1,2),ret(5.001,true,2,2)}
    end
    return {}
end
local result=C.record(state,at,0,120,rack,dry,sample,camera)
assert(nvis==128 and ncam==3 and #result.returns==1 and result.finale_ranges.corridor==id)
local one=result.returns[1]
assert(one.range_m==2 and one.number==1 and one.total==2 and not one.rain and one.intensity==.25)
assert(result.pavement_frame.sample_id=='final_camera_120' and result.pavement_frame.timestamp_s==result.time_s)
assert(result.mount.lever_arm_body_m[3]==2.4 and result.stored_pose==nil)
local projected=S.reconstruct(result,id)
assert(#projected.samples==1 and projected.pavement_frame==result.pavement_frame
    and projected.samples[1].sample_id=='122880')
local position=projected.samples[1].position_enu_m
assert(position[1]>at[1]-.6 and position[3]>100.4 and position[3]<100.5)
local function never() error('unexpected adapter call') end
local function none() return {} end
assert(C.record(state,at,0,119,rack,dry,none,never)==nil)
ncam=0
local camera_only=C.record(state,at,0,120,rack,dry,none,camera)
assert(ncam==3 and #camera_only.returns==0 and camera_only.pavement_frame)
state.lidar_enabled=false
assert(C.record(state,at,0,120,rack,dry,never,never)==nil)
state.lidar_enabled=true
state.first_slice_corridor='final_sector_port'
assert(C.record(state,at,0,120,rack,dry,never,never)==nil)
state.first_slice_corridor=nil
-- At the approach extension a roughly 1.7m downward return falls before
-- the authored profile and must be removed despite being inside the range cap.
local approach={start[1]-2,start[2],100}
assert(C.record(state,approach,0,119,rack,dry,function() return {ret(1.7)} end,never)==nil)
-- A lane-valid van near the live boundary still emits returns beyond the
-- wide strip. Retain only the in-strip estimated points in original order.
local side={start[1]+16,start[2]+.8,100}
local wet={lidar_raining=true,lens_obstruction=.1,rain_intensity=.8}
local yaw_rack={calibrated=false,yaw_error_rad=.19}
local channels=0
local mixed=C.record(state,side,0,119,yaw_rack,wet,function(_,dir,effective,cap,sigma,raining,ch,az,t)
    channels=channels+1
    assert(effective==96 and cap==5 and sigma==.005 and raining and t==119/60 and az>=91 and az<=99 and ch%2==0)
    assert(math.abs(dir[1]^2+dir[2]^2+dir[3]^2-1)<1e-10)
    return {ret(4.9,true)}
end,never)
assert(channels==144 and mixed and #mixed.returns==112 and not mixed.rack_calibrated)
assert(mixed.returns[1].rain and math.abs(mixed.mount.sensor_to_body_xyzw[3])==0)
-- Do not pass an invalid pulse through to review, even
-- when the capture tick and van state are otherwise eligible.
assert(not pcall(C.record,state,at,0,119,rack,dry,function() return {ret(-1)} end,never))
print('GSA_MTA_FINALE_SYNCHRONIZED_CAPTURE_PASS 60 Hz measured LiDAR and 4 Hz downward camera')
