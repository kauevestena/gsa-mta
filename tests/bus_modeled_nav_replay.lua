local p=assert(arg[1])
for _,n in ipairs({'codec','science','navigation','bus_gnss_observation','bus_observed_nav','bus_truth_resampler','bus_mems_observation','bus_modeled_nav_replay'}) do
    dofile(p..'/core/'..n..'.lua')
end
local G=GSA
local function zero()return {0,0,0}end
local function witness(ms,delta)
    return {pose_source='native_game_vehicle_truth_not_navigation_or_shutter',
        physical_clock={source='native_server_tick_not_sensor_epoch',elapsed_ms=ms,delta_ms=delta},
        physical_pose={position_enu_m={ms*.005,0,0},velocity_enu_mps={5,0,0},heading_cw_from_north_rad=math.pi/2}}
end
local function source(n)
    local truth=assert(G.bus_truth_resampler.new(witness(0,nil)))
    local rows={}
    for t=10,n*10,10 do
        local next_rows=assert(truth.advance(witness(t,10)))
        assert(#next_rows==1);rows[#rows+1]=next_rows[1]
    end
    return rows
end
local function initial()return {gyro_bias=zero(),accel_bias=zero(),gyro_scale=zero(),accel_scale=zero()}end
local function draws(n)
    local out={}
    for i=1,n do
        out[i]={imu={gyro_walk=zero(),accel_walk=zero(),gyro_white=zero(),accel_white=zero()}}
        if i%20==0 then out[i].gnss={sky={openness=1,signal_available=true,multipath_enu_m=zero()},
            common_enu_m=zero(),unit_draw=zero(),unit_heading_draw=0} end
    end
    return out
end
local function near(a,b)assert(math.abs(a-b)<1e-7,tostring(a)..' vs '..tostring(b))end
local truth=source(60)
local run=assert(G.bus_modeled_nav_replay.run(truth,initial(),draws(60)))
assert(run.source=='prepared_modeled_navigation_replay_not_native_sensor' and run.status=='running')
assert(#run.observations==60 and #run.estimates==21)
for i,row in ipairs(run.observations) do
    assert(row.sequence==i-1 and row.time_s==i*.01)
    assert((row.gnss~=nil)==(i%20==0) and (row.heading_observation~=nil)==(i%20==0))
    assert(row.ideal_specific_force_body_mps2==nil and row.position_enu_m==nil and row.yaw_rad==nil)
end
near(run.estimates[1].time_s,.4);near(run.estimates[1].position_enu_m[1],2)
local forward=G.science.rotate(run.estimates[1].body_to_map_xyzw,{1,0,0})
near(forward[1],1);near(forward[2],0)
local down=draws(60);down[20].gnss.sky.signal_available=false
down[20].gnss.unit_draw=nil;down[20].gnss.unit_heading_draw=nil
local out=assert(G.bus_modeled_nav_replay.run(truth,initial(),down))
assert(#out.estimates==1 and out.observations[20].gnss.solution=='unavailable' and out.observations[20].heading_observation.solution=='unavailable')
near(out.estimates[1].time_s,.6)
local no=draws(60);no[20].gnss=nil;assert(not G.bus_modeled_nav_replay.run(truth,initial(),no))
no=draws(60);no[1].gnss=no[20].gnss;assert(not G.bus_modeled_nav_replay.run(truth,initial(),no))
no=draws(60);no[59].imu.accel_white[1]=math.huge;assert(not G.bus_modeled_nav_replay.run(truth,initial(),no))
local wrong=source(60);wrong[40].gnss_due=false;assert(not G.bus_modeled_nav_replay.run(wrong,initial(),draws(60)))
assert(not G.bus_modeled_nav_replay.run(truth,initial(),draws(59)))
local repeated=assert(G.bus_modeled_nav_replay.run(truth,initial(),draws(60)))
near(repeated.estimates[1].position_enu_m[1],2)
print('GSA_MTA_BUS_MODELED_NAV_REPLAY_PASS 9')
