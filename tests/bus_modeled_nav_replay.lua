local p=assert(arg[1])
for _,n in ipairs({'codec','science','navigation','bus_sky_replay','original_common_gnss_reference','original_cell_multipath_reference','bus_gnss_observation','bus_observed_nav','bus_truth_resampler','bus_mems_observation','bus_modeled_nav_replay'}) do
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
-- Same explicit prepared draws, including nonzero random walk and noise,
-- in one replay or bounded batches, with no state retained after failure.
local inputs=draws(60)
for i=1,60 do
    inputs[i].imu.gyro_walk={i%5-2,1,0}
    inputs[i].imu.accel_walk={0,1,i%7-3}
    inputs[i].imu.gyro_white={0,0,.05}
    inputs[i].imu.accel_white={.01,-.02,0}
end
local stream=assert(G.bus_modeled_nav_replay.stream(initial()))
local combined=assert(G.bus_modeled_nav_replay.run(truth,initial(),inputs))
local function slice(rows,a,b)
    local out={};for i=a,b do out[#out+1]=rows[i] end;return out
end
assert(#assert(stream.advance({},{})).observations==0)
assert(not stream.advance(slice(truth,1,26),slice(inputs,1,26)))
local a=assert(stream.advance(slice(truth,1,17),slice(inputs,1,17)))
local bad_rows=slice(inputs,18,42);local saved=bad_rows[25].imu.gyro_white
bad_rows[25].imu.gyro_white={math.huge,0,0}
assert(not stream.advance(slice(truth,18,42),bad_rows))
bad_rows[25].imu.gyro_white=saved
local b=assert(stream.advance(slice(truth,18,42),slice(inputs,18,42)))
assert(not stream.advance(slice(truth,42,43),slice(inputs,42,43)))
local c=assert(stream.advance(slice(truth,43,60),slice(inputs,43,60)))
local obs,est={},{}
for _,batch in ipairs({a,b,c}) do
    for _,row in ipairs(batch.observations) do obs[#obs+1]=row end
    for _,row in ipairs(batch.estimates) do est[#est+1]=row end
end
assert(G.codec.encode(obs)==G.codec.encode(combined.observations))
assert(G.codec.encode(est)==G.codec.encode(combined.estimates))
assert(c.status==combined.status)
a.observations[1].gyro_body_rps[1]=999
assert(b.observations[1].gyro_body_rps[1]~=999)
print('GSA_MTA_BUS_MODELED_NAV_STREAM_PASS 8')


-- Explicit complete hemisphere evidence preserves the difference between a
-- genuine modeled outage and missing replay rays. It never enters the
-- estimator as a truth observation.
local function evidence(open)
    local rays={}
    for i=1,32 do
        rays[i]=i<=open and {state='clear'} or {state='blocked',distance_m=10,material='glass'}
    end
    return {ground_enu_m={1,0,0},rays=rays,multipath_enu_m=zero()}
end
local ray_inputs=draws(60)
for _,i in ipairs({20,40,60}) do
    ray_inputs[i].gnss.sky=nil
    ray_inputs[i].gnss.sky_rays=evidence(i==20 and 3 or 4)
end
local ray_replay=assert(G.bus_modeled_nav_replay.run(truth,initial(),ray_inputs))
assert(#ray_replay.sky_witnesses==3 and ray_replay.sky_witnesses[1].source=='prepared_32_ray_sky_witness_not_native_trace')
assert(ray_replay.observations[20].gnss.solution=='unavailable' and ray_replay.sky_witnesses[1].open_rays==3
    and ray_replay.sky_witnesses[1].openness==3/32 and not ray_replay.sky_witnesses[1].signal_available
    and ray_replay.sky_witnesses[2].near_reflective)
assert(ray_replay.observations[40].gnss.solution=='observed' and ray_replay.observations[40].gnss.dop==4.5
    and ray_replay.observations[40].gnss.sigma_m==6.75 and ray_replay.sky_witnesses[2].unknown_rays==0)
assert(ray_replay.observations[40].sky_witnesses==nil and ray_replay.observations[40].position_enu_m==nil)
local ray_stream=assert(G.bus_modeled_nav_replay.stream(initial()))
local r1=assert(ray_stream.advance(slice(truth,1,20),slice(ray_inputs,1,20)))
local bad_rays=ray_inputs[40].gnss.sky_rays.rays
local saved_ray=bad_rays[32];bad_rays[32]={state='unknown'}
local rejected,why=ray_stream.advance(slice(truth,21,40),slice(ray_inputs,21,40))
assert(not rejected and why=='incomplete_sky_replay')
bad_rays[32]=saved_ray
ray_inputs[40].gnss.sky={openness=1,signal_available=true,multipath_enu_m=zero()}
assert(not ray_stream.advance(slice(truth,21,40),slice(ray_inputs,21,40)))
ray_inputs[40].gnss.sky=nil
local r2=assert(ray_stream.advance(slice(truth,21,40),slice(ray_inputs,21,40)))
local r3=assert(ray_stream.advance(slice(truth,41,60),slice(ray_inputs,41,60)))
local robs,rest,rsky={},{},{}
for _,batch in ipairs({r1,r2,r3}) do
    for _,row in ipairs(batch.observations) do robs[#robs+1]=row end
    for _,row in ipairs(batch.estimates) do rest[#rest+1]=row end
    for _,row in ipairs(batch.sky_witnesses) do rsky[#rsky+1]=row end
end
assert(G.codec.encode(robs)==G.codec.encode(ray_replay.observations)
    and G.codec.encode(rest)==G.codec.encode(ray_replay.estimates)
    and G.codec.encode(rsky)==G.codec.encode(ray_replay.sky_witnesses))
print('GSA_MTA_BUS_MODELED_SKY_WITNESS_PASS 8')

-- Original .5 m / 30 s stationary shared error advances even at an
-- unavailable GNSS epoch, and a failed staged batch cannot consume its draw.
local init=initial();init.common_error_mode='original_correlated_prepared_draws'
local correlated=draws(60)
for _,i in ipairs({20,40,60}) do
    correlated[i].gnss.common_enu_m=nil
    correlated[i].gnss.common_unit_draw=i==20 and {1,-1,.5} or (i==60 and {1,0,-1} or zero())
end
correlated[20].gnss.sky.signal_available=false
correlated[20].gnss.unit_draw=nil
correlated[20].gnss.unit_heading_draw=nil
local corr=assert(G.bus_modeled_nav_replay.run(truth,init,correlated))
assert(corr.common_error_source=='original_correlated_prepared_draws_not_measurement'
    and corr.observations[20].gnss.solution=='unavailable')
local alpha=math.exp(-.2/30)
local innov=.5*math.sqrt(1-alpha*alpha)
local fix40=corr.observations[40].gnss
near(fix40.position_enu_m[1],2+.5*alpha)
near(fix40.position_enu_m[2],-.5*alpha)
near(fix40.position_enu_m[3],.25*alpha)
local fix60=corr.observations[60].gnss
near(fix60.position_enu_m[1],3+.5*alpha*alpha+innov)
near(fix60.position_enu_m[2],-.5*alpha*alpha)
near(fix60.position_enu_m[3],.25*alpha*alpha-innov)
assert(fix40.common_enu_m==nil and fix60.common_unit_draw==nil and corr.common_enu_m==nil)
local cstream=assert(G.bus_modeled_nav_replay.stream(init))
assert(assert(cstream.advance({},{})).common_error_source==corr.common_error_source)
local c1=assert(cstream.advance(slice(truth,1,20),slice(correlated,1,20)))
correlated[40].gnss.common_enu_m=zero()
local _,ambiguous=cstream.advance(slice(truth,21,40),slice(correlated,21,40))
assert(ambiguous=='ambiguous_common_error_input')
correlated[40].gnss.common_enu_m=nil
local save_draw=correlated[40].gnss.common_unit_draw;correlated[40].gnss.common_unit_draw=nil
local _,missing=cstream.advance(slice(truth,21,40),slice(correlated,21,40))
assert(missing=='invalid_prepared_common_draw')
correlated[40].gnss.common_unit_draw=save_draw
local saved_imu=correlated[40].imu.gyro_white
correlated[40].imu.gyro_white={math.huge,0,0}
assert(not cstream.advance(slice(truth,21,40),slice(correlated,21,40)))
correlated[40].imu.gyro_white=saved_imu
local c2=assert(cstream.advance(slice(truth,21,40),slice(correlated,21,40)))
local c3=assert(cstream.advance(slice(truth,41,60),slice(correlated,41,60)))
local cobs,cest={},{}
for _,batch in ipairs({c1,c2,c3}) do
    for _,row in ipairs(batch.observations) do cobs[#cobs+1]=row end
    for _,row in ipairs(batch.estimates) do cest[#cest+1]=row end
end
assert(G.codec.encode(cobs)==G.codec.encode(corr.observations) and G.codec.encode(cest)==G.codec.encode(corr.estimates))
assert(not G.bus_modeled_nav_replay.run(truth,initial(),correlated))
local malformed_init=initial();malformed_init.common_error_mode='unknown'
assert(not G.bus_modeled_nav_replay.stream(malformed_init))
print('GSA_MTA_BUS_MODELED_COMMON_ERROR_PASS 9')

-- Exact original outdoor city cell bias, distinct from common error and
-- independently generated unsigned-64 reference direction witnesses.
local bias=G.originalCellMultipathReference.city_bias
local cases={
    {{0,0,0},false,.475988331789856,.15308529648503133},
    {{9.999999,0,4},true,1.18997082947464,.3827132412125783},
    {{10,0,0},false,.25582254224940654,.42959844841089756},
    {{-.000001,0,0},false,.26475912798479845,.42414927106943034},
    {{0,-10,0},false,.06411641545466985,.4958720452588996},
    {{21474836470,-21474836480,0},false,-.2920926036030809,-.40581019075470914},
}
for _,row in ipairs(cases) do
    local b=assert(bias(row[1],row[2]));near(b[1],row[3]);near(b[2],row[4]);near(b[3],0)
end
assert(not bias({21474836480,0,0},false) and not bias({0,0,math.huge},false))
local ci=initial();ci.multipath_mode='original_outdoor_city_cell_bias'
local cdraw=draws(60)
for _,i in ipairs({20,40,60}) do
    cdraw[i].gnss.sky=nil
    cdraw[i].gnss.sky_rays=evidence(i==20 and 3 or 4)
    cdraw[i].gnss.sky_rays.multipath_enu_m=nil
end
-- First modeled epoch is unavailable; second is reflective; third has
-- the same city cell but a nonreflective (concrete) collision witness.
for i=5,32 do cdraw[60].gnss.sky_rays.rays[i].material='concrete' end
local cr=assert(G.bus_modeled_nav_replay.run(truth,ci,cdraw))
assert(cr.multipath_source=='original_outdoor_cell_bias_not_measurement')
assert(cr.observations[20].gnss.solution=='unavailable')
near(cr.observations[40].gnss.position_enu_m[1],2+cases[2][3])
near(cr.observations[60].gnss.position_enu_m[1],3+cases[1][3])
near(cr.observations[40].gnss.position_enu_m[2],cases[2][4])
near(cr.observations[60].gnss.position_enu_m[2],cases[1][4])
assert(cr.observations[40].gnss.multipath_enu_m==nil and cr.observations[40].gnss.cell_id==nil)
local cs=assert(G.bus_modeled_nav_replay.stream(ci))
assert(assert(cs.advance({},{})).multipath_source==cr.multipath_source)
local ca=assert(cs.advance(slice(truth,1,20),slice(cdraw,1,20)))
cdraw[40].gnss.sky_rays.multipath_enu_m=zero()
local _,ambig=cs.advance(slice(truth,21,40),slice(cdraw,21,40))
assert(ambig=='ambiguous_city_multipath_input')
cdraw[40].gnss.sky_rays.multipath_enu_m=nil
local cb=assert(cs.advance(slice(truth,21,40),slice(cdraw,21,40)))
local cc=assert(cs.advance(slice(truth,41,60),slice(cdraw,41,60)))
local obs2,est2={},{}
for _,batch in ipairs({ca,cb,cc}) do
    for _,row in ipairs(batch.observations) do obs2[#obs2+1]=row end
    for _,row in ipairs(batch.estimates) do est2[#est2+1]=row end
end
assert(G.codec.encode(obs2)==G.codec.encode(cr.observations)
    and G.codec.encode(est2)==G.codec.encode(cr.estimates))
local _,wrong_mode=G.bus_modeled_nav_replay.run(truth,ci,draws(60))
assert(wrong_mode=='city_multipath_requires_complete_sky')
ci.common_error_mode='original_correlated_prepared_draws'
for _,i in ipairs({20,40,60}) do
    cdraw[i].gnss.common_enu_m=nil
    cdraw[i].gnss.common_unit_draw=i==20 and {1,0,0} or zero()
end
local both=assert(G.bus_modeled_nav_replay.run(truth,ci,cdraw))
near(both.observations[40].gnss.position_enu_m[1],2+cases[2][3]+.5*alpha)
assert(both.common_error_source==corr.common_error_source and both.multipath_source==cr.multipath_source)
ci.multipath_mode='unknown'
assert(not G.bus_modeled_nav_replay.stream(ci))
print('GSA_MTA_BUS_MODELED_CITY_CELL_BIAS_PASS 13')

-- Original outdoor car sky cache is anchored at the last actual probe,
-- not the last GNSS epoch. A cell boundary may change the deterministic
-- multipath direction even while the reflection/sky result is reused.
local cached_truth=source(80)
for _,row in ipairs(cached_truth) do
    row.position_enu_m={9.25+row.tick*.025,0,0}
    row.velocity_enu_mps={2.5,0,0}
end
local cached_initial=initial()
cached_initial.multipath_mode='original_outdoor_city_cell_bias'
cached_initial.sky_mode='original_outdoor_city_cache'
local cached_draws=draws(80)
for _,i in ipairs({20,40,60,80}) do
    local g=cached_draws[i].gnss
    g.sky=nil
    if i==20 or i==60 then
        g.sky_rays=evidence(4)
        g.sky_rays.ground_enu_m=cached_truth[i].position_enu_m
        g.sky_rays.multipath_enu_m=nil
        if i==60 then
            for j=5,32 do g.sky_rays.rays[j].material='concrete' end
        end
    else g.reuse_cached_sky=true end
end
local cached=assert(G.bus_modeled_nav_replay.run(cached_truth,cached_initial,cached_draws))
assert(cached.sky_cache_source=='original_outdoor_city_sky_cache_not_native_trace')
for index,w in ipairs(cached.sky_witnesses) do
    assert(w.original_cache_reused==(index%2==0) and w.near_reflective==(index<=2))
    assert(w.open_rays==4 and w.unknown_rays==0)
end
near(cached.observations[20].gnss.position_enu_m[1],9.75+2.5*cases[1][3])
near(cached.observations[40].gnss.position_enu_m[1],10.25+2.5*cases[3][3])
near(cached.observations[60].gnss.position_enu_m[1],10.75+cases[3][3])
near(cached.observations[80].gnss.position_enu_m[1],11.25+cases[3][3])
local cache_stream=assert(G.bus_modeled_nav_replay.stream(cached_initial))
assert(assert(cache_stream.advance({},{})).sky_cache_source==cached.sky_cache_source)
local sa=assert(cache_stream.advance(slice(cached_truth,1,20),slice(cached_draws,1,20)))
cached_draws[40].gnss.sky_rays=cached_draws[20].gnss.sky_rays
local _,ambiguous_hit=cache_stream.advance(slice(cached_truth,21,40),slice(cached_draws,21,40))
assert(ambiguous_hit=='original_sky_cache_hit_requires_reuse')
cached_draws[40].gnss.sky_rays=nil
local sb=assert(cache_stream.advance(slice(cached_truth,21,40),slice(cached_draws,21,40)))
local fresh=cached_draws[60].gnss.sky_rays
cached_draws[60].gnss.sky_rays=nil;cached_draws[60].gnss.reuse_cached_sky=true
local _,miss=cache_stream.advance(slice(cached_truth,41,60),slice(cached_draws,41,60))
assert(miss=='original_sky_cache_reuse_without_hit')
cached_draws[60].gnss.reuse_cached_sky=nil;cached_draws[60].gnss.sky_rays=fresh
local ground=fresh.ground_enu_m;fresh.ground_enu_m={0,0,0}
local _,probe=cache_stream.advance(slice(cached_truth,41,60),slice(cached_draws,41,60))
assert(probe=='original_sky_cache_probe_position_mismatch')
fresh.ground_enu_m=ground
local ray=fresh.rays[32];fresh.rays[32]={state='unknown'}
local _,unknown=cache_stream.advance(slice(cached_truth,41,60),slice(cached_draws,41,60))
assert(unknown=='incomplete_sky_replay')
fresh.rays[32]=ray
local old_imu=cached_draws[60].imu.gyro_white;cached_draws[60].imu.gyro_white={math.huge,0,0}
assert(not cache_stream.advance(slice(cached_truth,41,60),slice(cached_draws,41,60)))
cached_draws[60].imu.gyro_white=old_imu
local sc=assert(cache_stream.advance(slice(cached_truth,41,60),slice(cached_draws,41,60)))
local sd=assert(cache_stream.advance(slice(cached_truth,61,80),slice(cached_draws,61,80)))
local co,ce,cw={},{},{}
for _,batch in ipairs({sa,sb,sc,sd}) do
    for _,row in ipairs(batch.observations) do co[#co+1]=row end
    for _,row in ipairs(batch.estimates) do ce[#ce+1]=row end
    for _,row in ipairs(batch.sky_witnesses) do cw[#cw+1]=row end
end
assert(G.codec.encode(co)==G.codec.encode(cached.observations)
    and G.codec.encode(ce)==G.codec.encode(cached.estimates)
    and G.codec.encode(cw)==G.codec.encode(cached.sky_witnesses))
local cache_without_city=initial();cache_without_city.sky_mode='original_outdoor_city_cache'
assert(not G.bus_modeled_nav_replay.stream(cache_without_city))
cached_draws[20].gnss.sky_rays.rays[4]={state='blocked',distance_m=10,material='glass'}
local outage_cache=assert(G.bus_modeled_nav_replay.run(cached_truth,cached_initial,cached_draws))
assert(outage_cache.observations[20].gnss.solution=='unavailable'
    and outage_cache.observations[40].gnss.solution=='unavailable'
    and outage_cache.sky_witnesses[2].original_cache_reused
    and outage_cache.observations[60].gnss.solution=='observed')
print('GSA_MTA_BUS_ORIGINAL_SKY_CACHE_PASS 12')
