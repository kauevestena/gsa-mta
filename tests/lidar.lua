-- LiDAR profiler (Gate E first slice): analytical ranges, physical-time
-- schedule, density versus speed, occlusion, reload/LOD-invariant QC.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar'}) do
    dofile(root..'/core/'..p..'.lua')
end
local L,K,S,P,N,J=GSA.lidar,GSA.contracts,GSA.science,GSA.platform,GSA.navigation,GSA.codec
local function near(a,b,tol) assert(math.abs(a-b)<=(tol or 1e-9),tostring(a)..' != '..tostring(b)) end
local c=K.get('lsia-runway-profiles')
local anchor={500000,7400000,100}
local targets=L.targets(c,anchor)
local refs={}
for _,p in ipairs(c.panels) do refs[p.id]=S.add(anchor,p.offset) end
local east=L.body_to_map(P.body_rotation(0,0,270))

-- Body axes: forward is the heading, left is 90 degrees counter-clockwise.
local f,l=S.rotate(east,{1,0,0}),S.rotate(east,{0,1,0})
near(f[1],1,1e-12);near(l[2],1,1e-12)
-- Eastbound at e=-10 between main-n2 (north, facing S) and main-s2 (south, facing N).
-- Sensor height 0.6+1.6=2.2 m; panels span 1..3 m, 9 m away on both sides.
local pose={position=S.add(anchor,{-10,0,0.6}),body_to_map_xyzw=east}
local returns=L.scan(pose,targets)
local by={}
for _,r in ipairs(returns) do by[r[1]]=r end
near(by[180][2],9000);near(by[0][2],9000) -- horizontal left and right
assert(by[180][3]==math.floor(255*0.6+0.5) and by[180][4]==1)
-- Up to atan(0.8/9) above and atan(1.2/9) below horizontal on each side.
assert(by[185] and not by[186] and by[173] and not by[172])
assert(by[7] and not by[8] and by[355] and not by[354])
assert(#returns==26)
near(by[185][2],math.floor(9000/math.cos(math.rad(5))+0.5))
-- Grazing: the cross-street panels lie in the scan plane at e=-8 and never return.
pose.position=S.add(anchor,{-8,0,0.6})
for _,r in ipairs(L.scan(pose,targets)) do assert(r[1]<=7 or r[1]>=353 or (r[1]>=173 and r[1]<=185)) end
-- Out of range: nothing within 40 m.
assert(#L.scan({position=S.add(anchor,{200,0,0.6}),body_to_map_xyzw=east},targets)==0)
-- Georeferencing through SCI-02 recovers the hit point on the panel plane.
local s=L.new(c.id)
L.record_pose(s,0,S.add(anchor,{-10,0,0.6}),east,0,'ideal')
L.record_pose(s,200,S.add(anchor,{-9,0,0.6}),east,0,'ideal')
local exact={position=S.add(anchor,{-9.75,0,0.6}),body_to_map_xyzw=east}
assert(L.record(s,50,L.scan(exact,targets)))
local product=L.process(s)
for _,point in ipairs(product.points) do
    local d=S.sub(point.enu_m,anchor)
    near(math.abs(d[2]),9,0.0006);near(d[1],-9.75,1e-6)
    if point.beam==180 then near(d[3],2.2,1e-6) end
end
assert(#product.points==26 and product.unreferenced==0)
print('PASS plane range and transform: analytical ranges, intensity, vertical extent, grazing, range limit, georeference')

-- Drive helper: straight pass at constant speed, server polled every tick(i) ms.
-- Lines are scanned at truth poses interpolated between polls; the recorded
-- trajectory is the estimated one (here: truth plus an optional offset).
local function drive(s,o)
    local rz=o.axis=='e' and (o.to>o.from and 270 or 90) or (o.to>o.from and 0 or 180)
    local q=L.body_to_map(P.body_rotation(0,0,rz))
    local duration=math.abs(o.to-o.from)/o.speed*1000
    local t0=o.t0 or 0
    local schedule=L.schedule(t0)
    local last,t,i=nil,t0,0
    local rng=N.rng(o.seed or 1)
    local stats={lines={},dropped=0}
    while true do
        local x=o.from+(o.to-o.from)*math.min(1,(t-t0)/duration)
        local pos=o.axis=='e' and S.add(anchor,{x,o.lane or 0,0.6}) or S.add(anchor,{o.lane or 0,x,0.6})
        local cur={t=t,position=pos,body_to_map_xyzw=q}
        L.record_pose(s,t,S.add(pos,o.offset or {0,0,0}),q,0,'ideal')
        for _,lt in ipairs(L.due(schedule,t)) do
            local at=L.pose_at(last,cur,lt)
            if at then assert(L.record(s,lt,L.scan(at,targets,rng)));stats.lines[#stats.lines+1]=lt
            else L.drop(s,1);stats.dropped=stats.dropped+1 end
        end
        last=cur
        if t-t0>=duration then break end
        i=i+1
        t=math.min(t0+math.ceil(duration),t+o.tick(i))
    end
    return stats
end
local function survey(speed,tick,seed)
    local s=L.new(c.id)
    drive(s,{axis='e',from=-30,to=30,speed=speed,tick=tick,seed=seed})
    drive(s,{axis='n',from=-5,to=30,speed=speed,tick=tick,seed=seed+1,t0=20000})
    return s,L.evaluate(L.process(s),refs)
end

-- Physical-time schedule: the same lines at 5 Hz, 30 Hz or irregular polling.
local function every(ms) return function() return ms end end
local jitter=N.rng(99)
local irregular=function() return 20+math.floor(jitter.uniform()*230) end
local a,qa=survey(10,every(200),5)
local b,qb=survey(10,every(33),5)
local r,qr=survey(10,irregular,5)
assert(a.scheduled==b.scheduled and a.scheduled==r.scheduled and a.dropped==0 and r.dropped==0)
assert(J.encode(a.lines)==J.encode(b.lines) and J.encode(a.lines)==J.encode(r.lines))
assert(J.encode(qa.cell_density)==J.encode(qb.cell_density) and J.encode(qa.cell_density)==J.encode(qr.cell_density))
near(qa.plane_rmse_m,qr.plane_rmse_m,1e-6)
-- A server stall longer than the interpolation limit drops its lines (counted, never invented).
local stalled=L.new(c.id)
local st=drive(stalled,{axis='e',from=-30,to=30,speed=10,seed=5,tick=function(i) return i==10 and 700 or 200 end})
assert(st.dropped==700/L.profiler.line_period_ms-1 and stalled.dropped==st.dropped)
assert(stalled.scheduled==#st.lines+st.dropped)
for _,t in ipairs(st.lines) do assert(t<=1800 or t>=2500) end
print(string.format('PASS schedule: %d lines identical at 5 Hz, 30 Hz and irregular polling; a 700 ms stall drops %d lines',
    a.scheduled,st.dropped))

-- Faster traverse reduces density; no compensating score.
local _,slow=survey(8,every(200),3)
local _,fast=survey(16,every(200),3)
assert(slow.status=='approved' and slow.area_coverage==1)
assert(fast.mean_density<slow.mean_density and fast.status=='rejected' and fast.reason=='coverage_limit')
assert(slow.plane_rmse_m<0.02)
-- The main street alone leaves the cross-street facades empty.
local main=L.new(c.id)
drive(main,{axis='e',from=-30,to=30,speed=8,tick=every(200),seed=4})
local q=L.evaluate(L.process(main),refs)
assert(q.status=='rejected' and q.covered_area_m2==32)
for _,id in ipairs({'cross-w1','cross-w2','cross-e1','cross-e2'}) do assert(#q.covered_cells[id]==0) end
print(string.format('PASS density: 8 m/s %.1f pts/m2 approved, 16 m/s %.1f pts/m2 rejected; one street covers 32/48 m2',
    slow.mean_density,fast.mean_density))

-- Occlusion: a parked truck in front of main-n2 takes the first return.
local truck={panels=c.panels,obstructions={{min={-11,5,0},max={-9,6,3}}}}
local blocked=L.targets(truck,anchor)
local hits=L.scan({position=S.add(anchor,{-10,0,0.6}),body_to_map_xyzw=east},blocked)
local left=0
for _,h in ipairs(hits) do
    if h[1]>=173 and h[1]<=185 then left=left+1;assert(h[2]<6500,'return behind the truck') end
end
assert(left>0)
-- Empty geometry, no returns, no points.
assert(#L.scan({position=S.add(anchor,{-10,0,0.6}),body_to_map_xyzw=east},{})==0)
local empty=L.new(c.id)
assert(L.evaluate(L.process(empty),refs).status=='insufficient')
print('PASS occlusion: first return on the obstruction, nothing behind; no returns gives insufficient')

-- Estimated trajectory: the same raw returns georeferenced on a 0.1 m north-biased
-- trajectory fail the plane residual; truth never enters processing.
local biased=L.new(c.id)
drive(biased,{axis='e',from=-30,to=30,speed=8,tick=every(200),seed=4,offset={0,0.10,0}})
assert(J.encode(biased.lines)==J.encode(main.lines))
local bq=L.evaluate(L.process(biased),refs)
assert(bq.plane_rmse_m>0.09 and bq.plane_rmse_m<0.11)
print(string.format('PASS estimated trajectory: identical raw returns, plane RMSE %.3f m from a 0.10 m pose bias',bq.plane_rmse_m))

-- Reload and LOD invariance, tamper rejection, bounded storage.
local saved=J.encode(a)
local restored=L.restore(saved)
assert(J.encode(restored)==saved)
local q2=L.evaluate(L.process(restored),refs)
assert(J.encode(q2)==J.encode(qa))
local productA=L.process(a)
local view=L.lod(productA.points,100)
assert(#view<=100 and #view>0 and #productA.points>100)
assert(J.encode(L.evaluate(productA,refs))==J.encode(qa))
local function tampered(edit) local d=J.decode(saved);edit(d);return not pcall(L.restore,J.encode(d)) end
assert(tampered(function(d) d.lines[1].r[1][1]=360 end))
assert(tampered(function(d) d.lines[1].r[1][3]=0 end))
assert(tampered(function(d) d.returns=d.returns+1 end))
assert(tampered(function(d) d.lines[2].t=d.lines[1].t end))
assert(tampered(function(d) d.settled=true end))
assert(tampered(function(d) d.trajectory[3][5]=d.trajectory[3][5]+400000 end))
assert(tampered(function(d) d.scheduled=0 end))
assert(tampered(function(d) d.pose_source='truth' end))
assert(tampered(function(d) d.lines[1].p=99 end))
-- Saves from before passes were recorded load as a single pass.
local legacy=J.decode(saved);legacy.passes=nil
for _,line in ipairs(legacy.lines) do line.p=nil end
local old=L.restore(J.encode(legacy))
assert(old.passes==1 and old.lines[#old.lines].p==1)
-- SCI-04: coverage, density and plane RMSE margins set stars and payment.
-- 10 m/s gives full coverage, about 1.0x-2.0x the minimum density, ~1 cm RMSE.
local quote=qa.settlement
local expected=(1+math.min(1,(qa.mean_density-8)/8)+math.max(0,math.min(1,(0.05-qa.plane_rmse_m)/0.035)))/3
near(quote.quality_margin,expected,1e-12)
assert(quote.stars==3+math.floor(2*expected+1e-9) and quote.payment==math.floor(c.payment*(0.8+0.2*expected)+1e-9))
assert(slow.settlement and slow.settlement.stars>=3 and fast.settlement==nil) -- only approved products are quoted
-- Delivery settles once at the quoted price and survives reload.
local settled=L.deliver(restored,refs)
assert(settled.status=='approved' and settled.payment==quote.payment and restored.stars==quote.stars)
assert(L.deliver(restored,refs).status=='already_settled')
local again=L.restore(J.encode(restored))
assert(again.settled and again.payment==quote.payment and again.stars==quote.stars)
local forged=J.decode(J.encode(restored));forged.payment=c.payment;forged.stars=3
assert(not pcall(L.restore,J.encode(forged)))
-- Storage is bounded; a full record refuses new returns.
local full=L.new(c.id)
local one={{180,9000,100,1}}
for i=1,L.limits.lines do assert(L.record(full,i,one)) end
local ok,why=L.record(full,L.limits.lines+1,one)
assert(not ok and why=='storage_full' and L.record(full,L.limits.lines+2,{}))
assert(#saved<70000,'raw record '..#saved..' bytes')
print(string.format('PASS reload and settlement: QC identical after restore and LOD view; tampering refused; %d stars, %d Coords, once; %d returns in %d bytes',
    quote.stars,quote.payment,a.returns,#saved))
