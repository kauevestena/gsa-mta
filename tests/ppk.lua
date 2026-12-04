-- PPK (MMS-03): autonomous live fixes, a base logging on a known mark, and
-- a rerun of the navigation filter on the raw log with time-matched
-- corrections, smoothed backwards. The rerun draws nothing new.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration','ppk'}) do
    dofile(root..'/core/'..p..'.lua')
end
local L,K,S,P,N,G,J=GSA.lidar,GSA.contracts,GSA.science,GSA.platform,GSA.navigation,GSA.ppk,GSA.codec
local anchor={500000,7400000,100}
local c=K.get('fc-ppk-storefronts')
assert(c and c.gnss=='autonomous' and c.navigation=='integrated' and c.base_mark and K.item['gnss-base'])
local refs={}
for _,p in ipairs(c.panels) do refs[p.id]=S.add(anchor,p.offset) end

-- The common-mode error: about a metre, slowly varying.
local peak,step={0,0,0},0
for t=0,600,0.2 do
    local e=G.common(t)
    local f=G.common(t+1)
    for i=1,3 do peak[i]=math.max(peak[i],math.abs(e[i]));step=math.max(step,math.abs(f[i]-e[i])) end
end
assert(peak[1]>0.5 and peak[1]<0.85 and peak[2]>0.4 and peak[3]>0.9 and peak[3]<1.2 and step<0.1)
-- Corrections exist only between base epochs that were logged: none before
-- the base started, none past its last epoch; between epochs, interpolated.
local base={start_ms=10000,last_ms=20000}
assert(G.correction(base,9999)==nil and G.correction(base,20000)==nil and G.correction(base,19999) and G.correction(base,10000))
local mid=G.correction(base,12500)
local lo,hi=G.correction(base,12000),G.correction(base,13000)
for i=1,3 do assert(math.abs(mid[i]-(lo[i]+hi[i])/2)<1e-9) end
for i=1,3 do
    local err=G.correction(base,15000)[i]-G.common(15)[i]
    assert(math.abs(err)<0.15) -- base noise only
end
print(string.format('PASS GNSS error and base: common-mode up to %.2f/%.2f/%.2f m (e/n/u), under %.2f m per second; corrections only inside the base log',
    peak[1],peak[2],peak[3],step))

-- Drive passes along the street with the live autonomous receiver,
-- logging raw measurements with each trajectory sample.
local truthAt={}
local function drive(s,nav,o)
    local targets=L.targets(c,anchor)
    local dir=o.to>o.from and 1 or -1
    local q=L.body_to_map(P.body_rotation(0,0,dir>0 and 270 or 90))
    local axes={forward={dir,0,0},right={0,-dir,0},up={0,0,1}}
    local from,to=o.from-dir*30,o.to+dir*30
    local duration=math.abs(to-from)/o.speed*1000
    local rng=N.rng(o.seed)
    local schedule,last,started,t=nil,nil,false,o.t0
    while true do
        local x=from+(to-from)*math.min(1,(t-o.t0)/duration)
        local truth=S.add(anchor,{x,0,0.6})
        local f=N.sense(nav,t/1000,{dir*o.speed,0,0},axes,truth,false,G.rover(t/1000))
        local inside=math.abs(x)<=40
        if inside and not started then started=true;L.begin_pass(s);schedule=L.schedule(t) end
        local cur={t=t,position=truth,body_to_map_xyzw=q}
        if inside and f then
            local e=N.at(f,t/1000)
            assert(L.record_pose(s,t,N.position(e),q,N.sigma_3d(e),'integrated',nav.measured))
            truthAt[t]=truth
            for _,lt in ipairs(L.due(schedule,t)) do
                local at=L.pose_at(last,cur,lt)
                if at then assert(L.record(s,lt,L.scan(at,targets,rng))) else L.drop(s,1) end
            end
            last=cur
        else last=nil end
        if t-o.t0>=duration then return t+200 end
        t=t+200
    end
end
local function survey(seed,t0,passes)
    local s=L.new(c.id)
    local nav=N.sensor(seed*31)
    local t=t0
    local ends={}
    for i=1,passes do
        local east=i%2==1
        t=drive(s,nav,{from=east and -40 or 40,to=east and 40 or -40,speed=8,t0=t,seed=seed*10+i})
        ends[i]=t
    end
    return s,ends
end
local function rms(rows)
    local ss,n=0,0
    for _,r in ipairs(rows) do
        local truth=truthAt[r[1]]
        ss=ss+(r[2]/1000-truth[1])^2+(r[3]/1000-truth[2])^2+(r[4]/1000-truth[3])^2;n=n+1
    end
    return math.sqrt(ss/n)
end

for seed=1,3 do
    local t0=seed*700000
    local s,ends=survey(seed,t0,1)
    -- Live: every return is excluded for pose uncertainty, and the live
    -- trajectory is off by the common-mode error.
    local live=L.evaluate(L.process(s),refs)
    assert(live.status~='approved' and live.uncertain>0)
    assert(rms(s.trajectory)>0.3)
    -- Base logging before and through the pass: approved.
    local b={start_ms=t0-60000,last_ms=ends[1]+5000}
    local view,stats=G.session(s,b)
    assert(stats.paired>=8 and stats.unpaired==0 and view.pose_source=='integrated+ppk')
    local q=L.evaluate(L.process(view),refs)
    assert(q.status=='approved' and q.uncertain==0 and q.settlement.stars>=4,tostring(q.reason))
    assert(rms(view.trajectory)<0.05)
    -- Forward-only would be worse between fixes: smoothing never raises sigma.
    local forward=G.trajectory(s,b,true)
    local better=0
    for i,r in ipairs(view.trajectory) do
        assert(forward[i][1]==r[1] and r[9]<=forward[i][9])
        if r[9]<forward[i][9] then better=better+1 end
    end
    assert(better>#view.trajectory/2)
    -- No future corrections: a base set up after the pass pairs nothing.
    local late,lateStats=G.session(s,{start_ms=ends[1],last_ms=ends[1]+60000})
    assert(lateStats.paired==0 and L.evaluate(L.process(late),refs).status~='approved')
    -- Nor does a base whose log stops before the pass.
    local _,earlyStats=G.session(s,{start_ms=t0-60000,last_ms=t0-1000})
    assert(earlyStats.paired==0)
    -- The rerun reads the log only: identical every time.
    local again=G.trajectory(s,b)
    for i,r in ipairs(view.trajectory) do for k=1,9 do assert(again[i][k]==r[k]) end end
    if seed==1 then
        print(string.format('PASS PPK rerun: live trajectory %.2f m RMS off truth and unusable; PPK %.3f m RMS, %d fixes corrected, %d stars; smoothing lowers sigma on %d/%d samples; a later base pairs nothing',
            rms(s.trajectory),rms(view.trajectory),stats.paired,q.settlement.stars,better,#view.trajectory))
    end
end

-- A base set up between two passes corrects only the second.
local s,ends=survey(4,3000000,2)
local _,stats=G.session(s,{start_ms=ends[1],last_ms=ends[2]+5000})
assert(stats.paired>=8 and stats.unpaired>=8)
local view=G.session(s,{start_ms=ends[1],last_ms=ends[2]+5000})
local q=L.evaluate(L.process(view),refs)
assert(q.status=='approved' and q.uncertain>0)
-- Saves keep the raw log and the base; tampering is refused.
s.base={start_ms=ends[1],last_ms=ends[2]+5000}
local raw=J.encode(s)
local r=L.restore(raw)
assert(r.base.start_ms==s.base.start_ms and #r.raw==#s.raw)
local q2=L.evaluate(L.process((G.session(r,r.base))),refs)
assert(q2.status==q.status and q2.covered_area_m2==q.covered_area_m2 and q2.plane_rmse_m==q.plane_rmse_m)
local d=J.decode(raw);d.raw[3][1]=d.raw[3][1]+1
assert(not pcall(L.restore,J.encode(d)))
d=J.decode(raw);table.remove(d.raw)
assert(not pcall(L.restore,J.encode(d)))
d=J.decode(raw);d.base.last_ms=d.base.start_ms-1
assert(not pcall(L.restore,J.encode(d)))
-- A base record only belongs to a contract without a correction network.
local other=L.new('lsia-underpass-strips');other.base={start_ms=0,last_ms=1}
assert(not pcall(L.restore,J.encode(other)))
-- A session logs raw measurements with every sample or with none.
local mixed=L.new(c.id)
assert(L.record_pose(mixed,0,anchor,{0,0,0,1},0,'integrated',{accel={0,0,0}}))
assert(select(2,L.record_pose(mixed,200,anchor,{0,0,0,1},0,'integrated'))=='raw_log_mismatch')
print(string.format('PASS PPK records: a base set up between passes corrects %d fixes and leaves %d autonomous (%d returns unusable, still approved); reload identical; tampered logs refused',
    stats.paired,stats.unpaired,q.uncertain))
