local root=assert(arg[1])
for _,m in ipairs({'codec','science','navigation','tunnel_pose'}) do dofile(root..'/core/'..m..'.lua') end
local N, Pose=GSA.navigation,GSA.tunnel_pose
local west,east={500656,7401820,100},{500904,7401820,100}
local function prediction(st,t,speed)
    assert(N.predict_imu(st,{time_s=t,specific_force_body_mps2={0,0,N.gravity_mps2},
        angular_rate_body_rps={0,0,0},dmi_speed_mps=speed}))
end
local function sample(s,at,tick)
    return Pose.capture(at,0,tick,N.stationary_evidence(s)).zupt_portal
end
local w=N.new('tactical')
assert(not N.stationary_evidence(w) and sample(w,west,1)==nil)
assert(N.update_gnss(w,{time_s=0,position_enu_m=west,sigma_m=.03,solution='rtk_fix'}))
for k=1,119 do prediction(w,k/60,0) end
assert(not N.update_zupt(w) and sample(w,west,119)==nil)
prediction(w,2,0)
assert(sample(w,west,120)==nil,'dwell without an applied update is not a stop')
assert(N.update_zupt(w))
assert(sample(w,west,120)==0)
local evidence=N.stationary_evidence(w)
assert(evidence.last_zupt_time_s==2 and evidence.position_enu_m==nil)
evidence.last_zupt_time_s=77
assert(N.stationary_evidence(w).last_zupt_time_s==2,'reader gets only a private evidence record')
for k=121,123 do prediction(w,k/60,1) end
assert(not N.update_zupt(w) and N.stationary_evidence(w).last_zupt_time_s==2)
assert(sample(w,west,123)==0,'the original recent-update interval is 61 ms')
prediction(w,124/60,1)
assert(sample(w,west,124)==nil,'stale evidence cannot credit the portal')
local e=N.new('tactical')
assert(N.update_gnss(e,{time_s=4,position_enu_m=east,sigma_m=.03,solution='rtk_fix'}))
for k=1,120 do prediction(e,4+k/60,0) end
-- A mathematically rejected correction must not create evidence.
local before=e.P
local singular={}
for i=1,6 do
    singular[i]={}
    for j=1,6 do singular[i][j]=(i==j and i>=4) and -(.01*.01) or 0 end
end
e.P=singular
assert(select(2,N.update_zupt(e))=='singular_innovation' and sample(e,east,360)==nil)
e.P=before
assert(N.update_zupt(e) and sample(e,east,360)==1)
assert(sample(N.new('tactical'),west,361)==nil)
print('PASS HIST-06 navigation stop evidence: actual correction, immutable timestamps and expiry')
