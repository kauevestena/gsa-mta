-- Profiler calibration (Gate D first slice): known perturbation recovery,
-- degenerate rejection, held-out validation and the effect on products.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration'}) do
    dofile(root..'/core/'..p..'.lua')
end
local L,K,S,P,N,J,B=GSA.lidar,GSA.contracts,GSA.science,GSA.platform,GSA.navigation,GSA.codec,GSA.calibration
local function near(a,b,tol) assert(math.abs(a-b)<=(tol or 1e-9),tostring(a)..' != '..tostring(b)) end
local anchor={500000,7400000,100}

-- Eigen-decomposition reconstructs a symmetric matrix.
local A={{4,1,0.5,0,0},{1,3,0.2,0,0.1},{0.5,0.2,2,0.3,0},{0,0,0.3,1,0.4},{0,0.1,0,0.4,0.5}}
local values,V=B.eigen(A)
for i=1,5 do for j=1,5 do
    local x=0
    for k=1,5 do x=x+V[i][k]*values[k]*V[j][k] end
    near(x,A[i][j],1e-10)
end end
-- The zero mount is the nominal profiler; a perturbed mount moves the lever forward only.
local zero=B.mount({0,0,0,0,0})
for i=1,3 do near(zero.lever_body_m[i],L.profiler.lever_body_m[i]) end
near(zero.sensor_to_body_xyzw[4],1);near(zero.time_offset_s,0)
local truth={math.rad(0.3),math.rad(-0.4),math.rad(0.3),0.05,0.010}
local physical=B.mount(truth,'physical')
near(physical.lever_body_m[1],0.05);near(physical.lever_body_m[3],1.6)
local f=S.rotate(physical.sensor_to_body_xyzw,{1,0,0})
near(math.atan2(f[2],f[1]),truth[3],1e-12) -- yaw turns forward toward left
print('PASS eigen-decomposition and mounting parameters')

-- Truth acquisition: the physical mount and a 20 ms sensor clock lag. Lines
-- are stamped in the sensor clock; the trajectory is the (ideal) estimate.
local function drive(s,c,o)
    local targets=L.targets(c,anchor)
    local q=L.body_to_map(P.body_rotation(0,0,o.to>o.from and 270 or 90))
    local duration=math.abs(o.to-o.from)/o.speed*1000
    local schedule=L.schedule(o.t0)
    local last,t=nil,o.t0
    local rng=N.rng(o.seed)
    local lag=math.floor(truth[5]*1000+0.5)
    while true do
        local x=o.from+(o.to-o.from)*math.min(1,(t-o.t0)/duration)
        local pos=S.add(anchor,{x,0,0.6})
        local cur={t=t,position=pos,body_to_map_xyzw=q}
        L.record_pose(s,t,S.add(pos,o.bias or {0,0,0}),q,0,'ideal')
        for _,lt in ipairs(L.due(schedule,t-lag)) do
            local at=L.pose_at(last,cur,lt+lag)
            if at then assert(L.record(s,lt,L.scan(at,targets,rng,physical))) else L.drop(s,1) end
        end
        last=cur
        if t-o.t0>=duration then break end
        t=math.min(o.t0+math.ceil(duration),t+200)
    end
    return o.t0+math.ceil(duration)+3000
end
local field=K.get('verdant-calibration-field')
local function refsOf(c)
    local out={}
    for _,p in ipairs(c.panels) do out[p.id]=S.add(anchor,p.offset) end
    return out
end
local fieldRefs=refsOf(field)
local function survey(passes)
    local s=L.new(field.id)
    local t=0
    for i,p in ipairs(passes) do
        L.begin_pass(s)
        t=drive(s,field,{from=p[1],to=p[2],speed=p[3],t0=t,seed=i,bias=p[4]})
    end
    return s,B.evaluate(s,fieldRefs)
end

-- Known perturbation: three passes at different speeds and directions.
local s,q=survey({{-30,30,6},{30,-30,12},{-30,30,9}})
assert(q.status=='approved' and q.passes==3,tostring(q.reason))
for i=1,5 do
    assert(math.abs(q.estimate[i]-truth[i])<=3*q.std[i] and q.std[i]<=B.max_std[i],B.names[i])
end
assert(q.heldout_rmse_m<0.012 and q.nominal_heldout_rmse_m>0.06)
local fieldSave=s
print(string.format('PASS recovery: lever %.3f m (truth 0.050), time offset %.1f ms (10.0), yaw %.3f deg (0.300); held-out RMSE %.3f m, nominal %.3f m',
    q.estimate[4],q.estimate[5]*1000,math.deg(q.estimate[3]),q.heldout_rmse_m,q.nominal_heldout_rmse_m))

-- Degenerate: at one constant speed a forward lever error and a time offset
-- shift points identically, so the pair cannot be separated.
local _,flat=survey({{-30,30,8},{30,-30,8},{-30,30,8}})
assert(flat.status=='rejected' and flat.reason=='unobservable' and flat.estimate==nil)
assert(table.concat(flat.weak,',')=='lever_forward,time_offset',table.concat(flat.weak,','))
-- Too few passes to fit and hold one out.
local _,two=survey({{-30,30,6},{30,-30,12}})
assert(two.status=='insufficient' and two.reason=='need_passes')
-- The held-out pass is independent: a 10 cm trajectory error there fails validation.
local _,bad=survey({{-30,30,6},{30,-30,12},{-30,30,9,{0,0.10,0}}})
assert(bad.status=='rejected' and bad.reason=='heldout_residual' and bad.heldout_rmse_m>0.05)
-- Raw records reload to the same estimate.
local again=B.evaluate(L.restore(J.encode(fieldSave)),fieldRefs)
for i=1,5 do near(again.estimate[i],q.estimate[i],1e-12) end
local settled=B.deliver(fieldSave,fieldRefs)
assert(settled.status=='approved' and settled.payment==field.payment and B.deliver(fieldSave,fieldRefs).status=='already_settled')
print('PASS degenerate rejection names lever_forward and time_offset; two passes insufficient; held-out trajectory error rejected; reload and settlement')

-- Products: angled facades fail with the nominal calibration, pass with the estimate.
local saw=K.get('lva-sawtooth-frontage')
local sawRefs=refsOf(saw)
local cal=B.mount(q.estimate,'field-v1')
local product=L.new(saw.id)
local t=drive(product,saw,{from=-30,to=30,speed=10,t0=0,seed=7})
drive(product,saw,{from=30,to=-30,speed=10,t0=t,seed=8})
local nominal=L.evaluate(L.process(product),sawRefs)
local calibrated=L.evaluate(L.process(product,cal),sawRefs)
assert(nominal.status=='rejected' and nominal.plane_rmse_m>0.10)
assert(calibrated.status=='approved' and calibrated.plane_rmse_m<0.012,tostring(calibrated.reason))
assert(L.process(product,cal).calibration_id=='field-v1' and L.process(product).calibration_id=='nominal')
-- Delivery settles with the calibration it is given, never silently nominal.
local copy=L.restore(J.encode(product))
assert(L.deliver(copy,sawRefs).status=='rejected' and not copy.settled)
assert(L.deliver(copy,sawRefs,cal).status=='approved' and copy.payment==saw.payment)
-- The street facades at the crossroads face the road squarely: the nominal
-- (factory) calibration is still adequate there.
local cross=K.get('lsia-runway-profiles')
local crossRefs=refsOf(cross)
local c1=L.new(cross.id)
drive(c1,cross,{from=-30,to=30,speed=8,t0=0,seed=9})
local crossQ=L.evaluate(L.process(c1),crossRefs)
assert(crossQ.covered_area_m2==32 and crossQ.plane_rmse_m<0.02)
print(string.format('PASS products: sawtooth plane RMSE %.3f m nominal, %.3f m calibrated; crossroads street %.3f m nominal',
    nominal.plane_rmse_m,calibrated.plane_rmse_m,crossQ.plane_rmse_m))
