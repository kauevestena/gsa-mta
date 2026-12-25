local path=assert(arg[1])
for _,n in ipairs({'codec','science','navigation','camera','panoramic_visibility','panoramic_quality','bus_lane',
    'bus_reference_sweep','bus_sky_replay','bus_gnss_observation','bus_observed_nav','bus_capture_readiness','bus_sweep_outcomes','bus_observation_clock'}) do dofile(path..'/core/'..n..'.lua') end
local B,N,J=GSA.bus_observed_nav,GSA.navigation,GSA.codec
local sqrt=math.sqrt(.5)
local T=36000
local function row(t,fix,heading,omega)
    return {time_s=t,gnss=fix,heading_cw_from_north_rad=heading,
        accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,omega or 0}}
end
local function no_block() return false end
local physical={time_s=T,position_enu_m={500900,7401030,100},
    body_to_map_xyzw={0,0,-sqrt,sqrt},velocity_enu_mps={0,0,0}}
local nav=B.new()
assert(B.update(nav,row(T-0.2,{solution='unavailable'})))
local missing,reason=B.reference_sweep(nav,physical,no_block)
assert(not missing and reason=='navigation_not_initialized')
local raw={solution='observed',position_enu_m={500901.25,7401029.5,101},sigma_m=1.40}
assert(B.update(nav,row(T-0.1,raw)))
assert(not B.at_shutter(nav,T-0.1)) -- GNSS position alone has not observed heading.
raw.position_enu_m[1]=1 -- The accepted record no longer aliases caller input.
assert(B.update(nav,row(T-.05,{solution='observed',position_enu_m={500901.25,7401029.5,101},sigma_m=1.4},math.pi/2-0.05)))
assert(B.update(nav,row(T,{solution='unavailable'})))
local estimate=assert(B.at_shutter(nav,T))
assert(estimate.position_enu_m[1]==500901.25 and estimate.position_enu_m[2]==7401029.5)
assert(estimate.last_gnss_age_s>0 and estimate.position_sigma_m>=1.40)
assert(estimate.body_to_map_xyzw[3]~=physical.body_to_map_xyzw[3])
local result=assert(B.reference_sweep(nav,physical,no_block))
assert(result.estimated_body_pose.position_enu_m[1]==500901.25 and #result.faces==6)
local observed=false
for _,f in ipairs(result.faces) do for _,t in ipairs(f.features) do
    if t.target_id=='bus_stop_port_01' then observed=true end
end end
assert(observed)
-- Altering the terrain truth shifts which image feature is seen but
-- cannot silently rewrite the estimated solution subsequently consumed.
local other=J.decode(J.encode(physical)); other.position_enu_m[2]=7401070
local shifted=assert(B.reference_sweep(nav,other,no_block))
assert(J.encode(result.faces)~=J.encode(shifted.faces))
assert(J.encode(result.estimated_body_pose)==J.encode(shifted.estimated_body_pose))
estimate.position_enu_m[1]=0
assert(B.at_shutter(nav,T).position_enu_m[1]==500901.25)
assert(not B.at_shutter(nav,T+1/20) and not B.at_shutter(nav,T-1/20))
local prior=J.encode(nav)
assert(not B.update(nav,row(T,{solution='unavailable'})))
assert(not B.update(nav,row(T+0.02,{solution='observed',position_enu_m={1,2,3},sigma_m=-1})))
assert(J.encode(nav)==prior)
assert(B.update(nav,row(T+0.04,{solution='unavailable'},nil,0.01)))
assert(B.at_shutter(nav,T+0.04).last_gnss_age_s>estimate.last_gnss_age_s)
assert(not B.reference_sweep(nav,physical,no_block)) -- No reuse of last shutter's pose.
local late=B.new()
assert(B.update(late,row(57599.8,{solution='observed',position_enu_m={500900,7401030,100},sigma_m=1.4})))
assert(B.update(late,row(57600,{solution='observed',position_enu_m={500900,7401030,100},sigma_m=1.4},math.pi/2)))
local timed=J.decode(J.encode(physical)); timed.time_s=57600
local closed,why=B.reference_sweep(late,timed,no_block)
assert(not closed and why=='survey_window_closed')
print('GSA_MTA_BUS_OBSERVED_NAVIGATION_PASS')

-- A frozen or fast-forwarded game clock never changes sensor ages or rays.
local separate=B.new()
local sec=2.125
local realtime=J.decode(J.encode(physical)); realtime.time_s=sec
assert(B.update(separate,row(sec-.25,{solution='observed',position_enu_m={500901.25,7401029.5,101},sigma_m=1.4})))
assert(B.update(separate,row(sec-.125,{solution='observed',position_enu_m={500901.25,7401029.5,101},sigma_m=1.4},math.pi/2)))
assert(B.update(separate,row(sec,{solution='unavailable'})))
local opened=assert(B.reference_sweep_at_calendar(separate,realtime,36000,no_block))
assert(opened.second_of_day==36000 and opened.estimated_body_pose.time_s==sec)
assert(#opened.faces==6 and B.at_shutter(separate,sec).last_gnss_age_s==.125)
local near_closed=assert(B.reference_sweep_at_calendar(separate,realtime,57599,no_block))
assert(J.encode(opened.faces)==J.encode(near_closed.faces))
assert(J.encode(opened.estimated_body_pose)==J.encode(near_closed.estimated_body_pose))
for _,sc in ipairs({0,35999,57600,86399}) do
    local denied,diagnostic=B.reference_sweep_at_calendar(separate,realtime,sc,no_block)
    assert(not denied and diagnostic=='survey_window_closed')
end
for _,sc in ipairs({-1,86400,math.huge,0/0,'36000',false}) do
    local denied,diagnostic=B.reference_sweep_at_calendar(separate,realtime,sc,no_block)
    assert(not denied and diagnostic=='invalid_calendar_time')
end
local denied,diagnostic=B.reference_sweep_at_calendar(separate,realtime,nil,no_block)
assert(not denied and diagnostic=='invalid_calendar_time')
assert(B.update(separate,row(sec+.25,{solution='unavailable'})))
assert(B.at_shutter(separate,sec+.25).last_gnss_age_s==.375)
denied,diagnostic=B.reference_sweep_at_calendar(separate,realtime,36000,no_block)
assert(not denied and diagnostic=='navigation_epoch_mismatch')
realtime.time_s=sec+.25
local at_same_minute=assert(B.reference_sweep_at_calendar(separate,realtime,36000,no_block))
assert(at_same_minute.estimated_body_pose.time_s==sec+.25)
print('GSA_MTA_BUS_INDEPENDENT_CLOCKS_PASS')

local G=GSA.bus_gnss_observation
local input={500900,7401030,100}
local sky={openness=.5,signal_available=true,multipath_enu_m={-.25,.5,1}}
local shared={.75,1,-.25}
local noise={.5,-.5,0}
local modeled=assert(G.synthesize(4.25,input,sky,shared,noise))
assert(modeled.solution=='observed' and modeled.profile=='gnss_navigation')
assert(modeled.time_s==4.25 and modeled.dop==3 and modeled.sigma_m==4.5)
assert(modeled.position_enu_m[1]==500902.75 and modeled.position_enu_m[2]==7401029.25 and modeled.position_enu_m[3]==100.75)
assert(modeled.truth_enu_m==nil and modeled.unit_draw==nil and modeled.multipath_enu_m==nil)
local receiver=B.new()
local prior_fix=J.decode(J.encode(modeled));prior_fix.time_s=4.05
assert(B.update(receiver,row(4.05,prior_fix)))
assert(B.update(receiver,row(4.25,modeled,math.pi/2)))
local estimate_actual=assert(B.at_shutter(receiver,4.25))
assert(J.encode(estimate_actual.position_enu_m)==J.encode(modeled.position_enu_m))
assert(J.encode(estimate_actual.position_enu_m)~=J.encode(input))
local prior_receiver=J.encode(receiver)
local rejected,error_reason=B.update(receiver,row(4.5,modeled))
assert(not rejected and error_reason=='gnss_epoch_mismatch' and J.encode(receiver)==prior_receiver)
local unusable={openness=.0999,signal_available=true}
local dropout=assert(G.synthesize(4.5,input,unusable))
assert(dropout.solution=='unavailable' and dropout.position_enu_m==nil and dropout.sigma_m==nil)
assert(B.update(receiver,row(4.5,dropout)) and B.at_shutter(receiver,4.5).last_gnss_age_s==.25)
local disabled=assert(G.synthesize(4.75,input,{openness=1,signal_available=false}))
assert(disabled.solution=='unavailable' and disabled.dop==1)
sky.openness=.1
local edge=assert(G.synthesize(5,input,sky,shared,noise))
assert(edge.solution=='observed' and math.abs(edge.sigma_m-6.9)<1e-12)
assert(not G.synthesize(5,input,sky,shared) and not G.synthesize(5,input,sky,shared,{0/0,0,0}))
assert(not G.synthesize(-1,input,sky,shared,noise))
assert(not G.synthesize(5,input,{openness=1.01,signal_available=true},shared,noise))
print('GSA_MTA_BUS_MODELED_GNSS_PASS')

local heading_epoch=6
local heading_fix=assert(G.synthesize(heading_epoch,input,sky,shared,noise))
local function synth(velocity,draw,fix,t,bearing)
    return G.synthesize_heading(t or heading_epoch,bearing or 0,velocity,fix or heading_fix,draw)
end
for _,velocity in ipairs({{0,0,0},{0,.499,0},{0,-5,0},{3,0,0},{0,0,10}}) do
    local absent=assert(synth(velocity))
    assert(absent.solution=='unavailable' and absent.heading_cw_from_north_rad==nil and absent.sigma_rad==nil)
end
local unavailable=assert(G.synthesize(heading_epoch,input,{openness=1,signal_available=false}))
assert(synth({0,5,0},nil,unavailable).solution=='unavailable')
assert(not synth({0,.5,0},nil) and not synth({0,.5,0},1,heading_fix,heading_epoch+.2))
local qualified=assert(synth({0,.5,0},1))
assert(qualified.solution=='observed' and qualified.profile=='heading_level_2' and qualified.sigma_rad==math.pi/180)
assert(math.abs(qualified.heading_cw_from_north_rad-math.rad(359))<1e-12)
local eastward=assert(synth({.51,0,0},-1,heading_fix,heading_epoch,math.pi/2))
assert(math.abs(eastward.heading_cw_from_north_rad-math.rad(91))<1e-12)
local started=B.new()
local still=row(heading_epoch,heading_fix)
still.heading_observation=assert(synth({0,.499,0}))
assert(B.update(started,still) and not B.at_shutter(started,heading_epoch))
local next_epoch=heading_epoch+.2
local next_fix=assert(G.synthesize(next_epoch,input,sky,shared,noise))
local advancing=row(next_epoch,next_fix)
advancing.heading_observation=qualified
local previous=J.encode(started)
assert(not B.update(started,advancing) and J.encode(started)==previous)
advancing.heading_observation=assert(synth({0,1,0},1,next_fix,next_epoch))
assert(B.update(started,advancing) and B.at_shutter(started,next_epoch))
local outage=heading_epoch+.4
local absent_fix=assert(G.synthesize(outage,input,{openness=0,signal_available=false}))
local interrupted=row(outage,absent_fix)
interrupted.heading_observation=assert(synth({0,10,0},nil,absent_fix,outage))
assert(B.update(started,interrupted) and B.at_shutter(started,outage).last_gnss_age_s>0)
print('GSA_MTA_BUS_HEADING_AVAILABILITY_PASS')

local Sky=GSA.bus_sky_replay
local function near(a,b)
    assert(math.abs(a-b)<1e-7,tostring(a)..' vs '..tostring(b))
end
local calls=0
local complete=assert(Sky.sample({500900,7401030,100},function(start,finish,i)
    calls=calls+1
    assert(i==calls)
    local x,y,z=finish[1]-start[1],finish[2]-start[2],finish[3]-start[3]
    near(start[3],101.8)
    near(math.sqrt(x*x+y*y+z*z),250)
    near(z/250,(i-.5)/32)
    if i==1 then near(y,0); near(x,249.969480559) end
    if i==2 then assert(x<0 and y>0) end
    -- A narrow sky opening still resolves 4/32, just above the original cutoff.
    if i<=4 then return {state='clear'} end
    return {state='blocked',distance_m=i==5 and 15 or 40,material='glass'}
end))
assert(calls==32 and complete.status=='modeled' and complete.openness==.125)
assert(complete.signal_available and complete.near_reflective and complete.blocked_rays==28)
local lost=assert(Sky.sample({0,0,0},function(_,_,i)
    if i<=3 then return {state='clear'} end
    return {state='blocked',distance_m=15.001,material='metal'}
end))
assert(not lost.signal_available and not lost.near_reflective and lost.openness==3/32)
local short=assert(Sky.sample({0,0,0},function(_,_,i)
    if i==1 then return nil end -- unavailable collision scene is NOT open sky
    if i==2 then return {state='blocked',distance_m=250.01} end
    return {state='clear'}
end))
assert(short.status=='incomplete' and short.unknown_rays==2 and short.open_rays==30)
assert(short.openness==nil and short.signal_available==nil and short.near_reflective==nil)
print('GSA_MTA_BUS_SKY_REPLAY_PASS')

-- A complete sky replay may feed a raw measurement; an incomplete one
-- cannot be cast as a blocked sky or consumed as a new navigation epoch.
local function skyline(open_count)
    return function(_,_,i)
        if i<=open_count then return {state='clear'} end
        return {state='blocked',distance_m=12,material='glass'}
    end
end
local truth,ground={10,20,30},{9,19,25}
local errors={multipath_enu_m={.2,-.1,.3},common_enu_m={.5,-.3,.4},unit_draw={1,0,-1}}
local fix,why,sky=G.synthesize_from_sky_replay(0,truth,ground,skyline(4),errors)
assert(fix and not why and sky.open_rays==4 and sky.near_reflective)
near(fix.sigma_m,6.75)
near(fix.position_enu_m[1],17.45); near(fix.position_enu_m[2],19.6); near(fix.position_enu_m[3],23.95)
assert(fix.position_enu_m~=truth and sky.multipath_enu_m==nil)
local missing,missing_reason=G.synthesize_from_sky_replay(0,truth,ground,skyline(4))
assert(not missing and missing_reason=='missing_available_epoch_errors')
local actual_outage=assert(G.synthesize_from_sky_replay(.2,truth,ground,skyline(3)))
assert(actual_outage.solution=='unavailable' and actual_outage.position_enu_m==nil)
local incomplete,incomplete_reason,partial=G.synthesize_from_sky_replay(.4,truth,ground,function(_,_,i)
    if i==32 then return nil end
    return {state='clear'}
end,errors)
assert(not incomplete and incomplete_reason=='incomplete_sky_replay' and partial.unknown_rays==1)

local replay=B.new()
local first=row(0,fix)
first.heading_observation=assert(G.synthesize_heading(0,0,{0,1,0},fix,0))
assert(B.update(replay,first))
assert(not B.at_shutter(replay,0) and replay.status=='waiting_velocity')
local second_fix=assert(G.synthesize_from_sky_replay(.2,truth,ground,skyline(4),errors))
local second=row(.2,second_fix)
second.heading_observation=assert(G.synthesize_heading(.2,0,{0,1,0},second_fix,0))
assert(B.update(replay,second))
near(assert(B.at_shutter(replay,.2)).position_enu_m[1],17.45)
local second_outage=J.decode(J.encode(actual_outage));second_outage.time_s=.4
local third=row(.4,second_outage)
third.heading_observation=assert(G.synthesize_heading(.4,0,{0,1,0},second_outage,nil))
assert(third.heading_observation.solution=='unavailable' and B.update(replay,third))
near(assert(B.at_shutter(replay,.4)).last_gnss_age_s,.2)
assert(not B.at_shutter(replay,.6))
print('GSA_MTA_BUS_GNSS_SKY_CHAIN_PASS')

-- Original Level 3 cadence: first IMU at 0.01, first GNSS/heading at
-- 0.20, then one GNSS/heading packet per twenty inertial records.
local Clock=GSA.bus_observation_clock
local timeline=Clock.new()
local imu={accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}}
local function packet(t,c,gnss)
    local sample=assert(G.synthesize_from_sky_replay(t,truth,ground,skyline(c),errors))
    local h=assert(G.synthesize_heading(t,0,{0,1,0},sample,0))
    return {gnss=gnss or sample,heading_observation=h}
end
local nfix,outages,missing,inertial=0,0,0,0
local statuses={observed_gnss=function() nfix=nfix+1 end,modeled_gnss_outage=function() outages=outages+1 end,
    missing_gnss_evidence=function() missing=missing+1 end,imu_only=function() inertial=inertial+1 end}
for tick=1,80 do
    local t=tick*.01
    local source=nil
    if tick==20 or tick==80 then source=packet(t,4)
    elseif tick==40 then source=packet(t,3) end
    if tick==19 then
        local old=J.encode(timeline)
        local ret,why=Clock.step(timeline,tick+1,imu,nil)
        assert(not ret and why=='missing_or_out_of_order_imu_tick' and J.encode(timeline)==old)
        ret,why=Clock.step(timeline,tick,imu,packet(t,4))
        assert(not ret and why=='off_cadence_gnss_packet' and J.encode(timeline)==old)
    end
    if tick==20 then
        local old=J.encode(timeline)
        local ret,why=Clock.step(timeline,tick,imu,packet(t,4,packet(t-.01,4).gnss))
        assert(not ret and why=='gnss_epoch_mismatch' and J.encode(timeline)==old)
    end
    local state=assert(Clock.step(timeline,tick,imu,source))
    statuses[state]()
    if tick==19 then assert(not Clock.at_shutter(timeline,t)) end
    if tick==80 then near(assert(Clock.at_shutter(timeline,t)).last_gnss_age_s,0) end
    if tick==20 or tick==40 or tick==60 then assert(not Clock.at_shutter(timeline,t)) end
end
assert(nfix==2 and outages==1 and missing==1 and inertial==76 and timeline.next_tick==81)
assert(not Clock.at_shutter(timeline,.805)) -- no unrecorded physical pose
print('GSA_MTA_BUS_RECORDED_CADENCE_PASS')

-- The six-face reference capture can consume the exact cadence estimate,
-- including GNSS age/sigma while coasting; that provenance does not score
-- quality and does not enter visibility or replace the true exposure pose.
local timed_rig=Clock.new()
local captured={}
local environment={}
for _,face in ipairs(assert(GSA.camera.panoramic_rig('car'))) do
    environment[face.id]={sun_angle_rad=1,base_clipping_fraction=0,lens_obstruction_fraction=0}
end
for tick=1,80 do
    local t=tick*.01
    local packet=nil
    if tick==20 or tick==40 or tick==60 or tick==80 then
        local q=assert(G.synthesize_from_sky_replay(t,physical.position_enu_m,ground,skyline(tick==60 and 3 or 32),errors))
        packet={gnss=q,heading_observation=assert(G.synthesize_heading(t,math.pi/2,{1,0,0},q,0))}
    end
    assert(Clock.step(timed_rig,tick,imu,packet))
    if tick==19 or tick==50 then
        local capture=J.decode(J.encode(physical)); capture.time_s=t
        local resources={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=1594}
        local states={}
        for _,face in ipairs({'front','right','back','left','up','down'}) do
            states[face]={sequence_exhausted=false,pending_queue_count=0}
        end
        states.right.sequence_exhausted=true
        states.back.pending_queue_count=1
        local before=J.encode({resources=resources,states=states,session=timed_rig})
        if tick==19 then
            local missing,why=Clock.reference_attempt(timed_rig,'car',capture,36000,30,resources,states,no_block,environment)
            assert(not missing and why=='wait_navigation')
        else
            -- Physical sensor time .50 s, physical 60Hz scheduler tick 30,
            -- and game calendar 10:00 are three distinct inputs.
            local a=assert(Clock.reference_attempt(timed_rig,'car',capture,36000,30,resources,states,no_block,environment))
            assert(a.source=='original_reference_simulation' and a.second_of_day==36000 and #a.faces==4)
            assert(a.estimated_body_pose.time_s==.5 and a.navigation_quality.last_gnss_age_s>=.09)
            assert(a.outcomes.storage_units_used==4 and a.outcomes.shutter and a.outcomes.saturated_dropped_count==1)
            assert(a.outcomes.reject_reasons.right=='sensor_sequence_exhausted' and a.outcomes.reject_reasons.back=='sensor_queue_saturated')
            local full=assert(Clock.reference_sweep(timed_rig,capture,36000,no_block,environment))
            local expected={}
            for _,f in ipairs(full.faces) do
                if f.sensor_id~='camera-360-right' and f.sensor_id~='camera-360-back' then expected[#expected+1]=f end
            end
            assert(J.encode(expected)==J.encode(a.faces))
            assert(J.encode(full.estimated_body_pose)==J.encode(a.estimated_body_pose))
            local bad_env=J.decode(J.encode(environment))
            for _,e in pairs(bad_env) do e.base_clipping_fraction=1 end
            local rejected_quality=assert(Clock.reference_attempt(timed_rig,'car',capture,36000,30,resources,states,no_block,bad_env))
            assert(#rejected_quality.faces==4 and rejected_quality.outcomes.storage_units_used==4)
            assert(rejected_quality.outcomes.shutter and #rejected_quality.outcomes.quality_passed_face_ids==0
                and #rejected_quality.outcomes.visible_feature_ids==0 and rejected_quality.outcomes.required_stop_count==0)
            local saturated={}
            for id in pairs(states) do saturated[id]={sequence_exhausted=false,pending_queue_count=1} end
            local no_face=assert(Clock.reference_attempt(timed_rig,'car',capture,36000,30,resources,saturated,nil,nil))
            assert(#no_face.faces==0 and not no_face.outcomes.shutter and no_face.outcomes.storage_units_used==0
                and no_face.outcomes.saturated_dropped_count==6)
            local wait=assert(Clock.reference_attempt(timed_rig,'car',capture,36000,29,resources,states,nil,nil))
            assert(#wait.faces==0 and not wait.outcomes.shutter and wait.outcomes.storage_units_used==0)
            assert(not Clock.reference_attempt(timed_rig,'car',capture,36000,30,resources,states,no_block,nil))
            local reject,why=Clock.reference_attempt(timed_rig,'car',capture,57600,30,resources,states,no_block,environment)
            assert(not reject and why=='survey_window_closed')
            resources.used_storage_units=1595
            reject,why=Clock.reference_attempt(timed_rig,'car',capture,36000,30,resources,states,no_block,environment)
            assert(not reject and why=='virtual_storage_full')
            resources.used_storage_units=1594
            print('GSA_MTA_BUS_RECORDED_REFERENCE_ATTEMPT_PASS 4')
        end
        assert(before==J.encode({resources=resources,states=states,session=timed_rig}))
    end
    if tick==19 or tick%20==0 then
        local capture=J.decode(J.encode(physical)); capture.time_s=t
        if tick==19 or tick==20 then
            local fail,why=Clock.reference_sweep(timed_rig,capture,36000,no_block,environment)
            assert(not fail and why=='navigation_not_initialized')
        else
            local a=assert(Clock.reference_sweep(timed_rig,capture,36000,no_block,environment))
            local v=assert(Clock.at_shutter(timed_rig,t))
            assert(#a.faces==6 and a.second_of_day==36000)
            assert(a.estimated_body_pose.time_s==t and J.encode(a.estimated_body_pose.position_enu_m)==J.encode(v.position_enu_m))
            assert(J.encode(a.estimated_body_pose.position_enu_m)~=J.encode(capture.position_enu_m))
            near(a.navigation_quality.last_gnss_age_s,(tick==40 or tick==80) and 0 or t-.4)
            near(a.navigation_quality.position_sigma_m,v.position_sigma_m)
            assert(a.navigation_quality.accepted==nil)
            captured[tick]=a
            if tick==60 then
                local shifted=J.decode(J.encode(capture)); shifted.position_enu_m[2]=7401070
                local other=assert(Clock.reference_sweep(timed_rig,shifted,57599,no_block,environment))
                assert(J.encode(other.faces)~=J.encode(a.faces))
                assert(J.encode(other.estimated_body_pose)==J.encode(a.estimated_body_pose))
                assert(J.encode(other.navigation_quality)==J.encode(a.navigation_quality))
                local fail,why=Clock.reference_sweep(timed_rig,capture,57600,no_block,environment)
                assert(not fail and why=='survey_window_closed')
                capture.time_s=t-.01
                fail,why=Clock.reference_sweep(timed_rig,capture,36000,no_block,environment)
                assert(not fail and why=='navigation_epoch_mismatch')
            end
        end
    end
end
assert(J.encode(captured[40].faces)==J.encode(captured[60].faces))
assert(captured[60].navigation_quality.position_sigma_m>captured[40].navigation_quality.position_sigma_m)
assert(captured[80].navigation_quality.position_sigma_m<captured[60].navigation_quality.position_sigma_m)
local R=GSA.bus_reference_sweep
local ray,camera_face=nil,nil
for _,face in ipairs(captured[60].faces) do
    for _,feature in ipairs(face.features) do
        if feature.target_id=='bus_stop_port_01' then
            camera_face=face
            ray=assert(R.estimated_ray(captured[60],face.sensor_id,feature.target_id))
        end
    end
end
assert(ray and camera_face and #ray.origin==3 and #ray.direction==3)
local estimated=captured[60].estimated_body_pose
local v=GSA.science.add(estimated.position_enu_m,GSA.science.rotate(estimated.body_to_map_xyzw,camera_face.lever_arm_body_m))
local actual=GSA.science.add(physical.position_enu_m,GSA.science.rotate(physical.body_to_map_xyzw,camera_face.lever_arm_body_m))
for k=1,3 do near(ray.origin[k],v[k]) end
assert(J.encode(ray.origin)~=J.encode(actual))
print('GSA_MTA_BUS_SHUTTER_NAVIGATION_PROVENANCE_PASS')


-- Original body X points along the observed heading, not ninety degrees
-- from it. Verify the estimated front camera optical axis and both IMU
-- horizontal components in all four cardinal orientations.
local S,C=GSA.science,GSA.camera
local function near3(a,b)
    for i=1,3 do assert(math.abs(a[i]-b[i])<1e-8, J.encode({actual=a,expected=b})) end
end
local front=assert(C.panoramic_rig('car'))[1]
for _,heading in ipairs({0,math.pi/2,math.pi,3*math.pi/2}) do
    local state=B.new()
    assert(B.update(state,row(.0,{solution='observed',position_enu_m={500900,7401030,100},sigma_m=1.4})))
    assert(B.update(state,row(.2,{solution='observed',position_enu_m={500900,7401030,100},sigma_m=1.4},heading)))
    local pose=assert(B.at_shutter(state,.2))
    local forward={math.sin(heading),math.cos(heading),0}
    local left={-math.cos(heading),math.sin(heading),0}
    near3(S.rotate(pose.body_to_map_xyzw,{1,0,0}),forward)
    near3(S.rotate(pose.body_to_map_xyzw,{0,1,0}),left)
    local ray=assert(C.map_ray(front.intrinsics,{front.intrinsics.cx,front.intrinsics.cy},{
        trajectory={pose},estimated_time_offset_s=0,lever_arm_body_m=front.lever_arm_body_m,
        sensor_to_body_xyzw=front.sensor_to_body_xyzw},.2))
    near3(ray.direction,forward)
    assert(B.update(state,{time_s=.3,accel_body_mps2={2,1,N.gravity_mps2},gyro_body_rps={0,0,0}}))
    near3(state.nav.velocity_enu_mps,S.add(S.scale(forward,.2),S.scale(left,.1)))
    assert(B.update(state,{time_s=.4,accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={.1,0,0}}))
    local rolled=assert(B.at_shutter(state,.4))
    -- A pure original body-X roll leaves the forward direction fixed.
    near3(S.rotate(rolled.body_to_map_xyzw,{1,0,0}),forward)
end
print('GSA_MTA_BUS_CANONICAL_NAVIGATION_AXES_PASS 4')

-- Direct conformance to the original initialization fixture, not a new
-- RTK gate: heading and two fresh measured positions are mandatory.
local input_file=assert(io.open(path..'/../../tests/fixtures/original-navigation-initialization.json','rb'))
local initial=J.decode(input_file:read('*a'));input_file:close()
assert(initial.earlier_fix_age_limit_ms==1000)
for _,case in ipairs(initial.cases) do
    local state=B.new()
    if case.earlier_fix~=J.null then
        local p=case.earlier_fix
        assert(B.update(state,row(p.time_ms/1000,{solution='observed',position_enu_m=p.enu_m,sigma_m=1.5,dop=2})))
    end
    local current=case.current_fix
    local heading=case.heading_time_ms~=J.null and math.pi/2 or nil
    assert(B.update(state,row(current.time_ms/1000,{solution='observed',position_enu_m=current.enu_m,sigma_m=1.5,dop=2},heading)))
    assert(state.status==case.status,case.id)
    local pose=B.at_shutter(state,current.time_ms/1000)
    if case.velocity_enu_mps==J.null then
        assert(not pose and not state.nav.initialized)
    else
        assert(pose and state.nav.initialized)
        near3(state.nav.velocity_enu_mps,case.velocity_enu_mps)
        near3(pose.position_enu_m,current.enu_m)
        near3(S.rotate(pose.body_to_map_xyzw,{1,0,0}),{1,0,0})
        near(state.nav.P[1][1],2.25);near(state.nav.P[4][4],4.5)
    end
end
local stale=B.new()
assert(B.update(stale,row(0,{solution='observed',position_enu_m={1,2,3},sigma_m=1},0)))
assert(not B.at_shutter(stale,0))
assert(B.update(stale,row(.2,{solution='observed',position_enu_m={1,2,3},sigma_m=1})))
assert(stale.status=='waiting_heading' and not B.at_shutter(stale,.2))
local before=J.encode(stale)
assert(not B.update(stale,row(.3,{solution='unavailable'},0)) and J.encode(stale)==before)
print('GSA_MTA_BUS_ORIGINAL_NAVIGATION_INITIALIZATION_PASS 4')
