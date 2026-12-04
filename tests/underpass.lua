-- LiDAR with an integrated trajectory under a GNSS outage: pose-uncertainty
-- gating, strip agreement between passes, and the speed window they imply.
-- The synthetic unit is the same N.sensor/N.sense the server steps at 5 Hz.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration'}) do
    dofile(root..'/core/'..p..'.lua')
end
local L,K,S,P,N,J=GSA.lidar,GSA.contracts,GSA.science,GSA.platform,GSA.navigation,GSA.codec
local anchor={500000,7400000,100}
local c=K.get('lsia-underpass-strips')
local refs={}
for _,p in ipairs(c.panels) do refs[p.id]=S.add(anchor,p.offset) end
local function outage(pos)
    local e,n=pos[1]-anchor[1],pos[2]-anchor[2]
    for _,o in ipairs(c.gnss_outages) do
        if e>=o.min[1] and e<=o.max[1] and n>=o.min[2] and n<=o.max[2] then return true end
    end
    return false
end

-- Uncertainty grows with time in the outage, almost independent of the unit:
-- only the jerk-inflated process noise varies with the measurement noise.
local sigmas={}
for seed=1,3 do
    local nav=N.sensor(seed)
    local axes={forward={1,0,0},right={0,-1,0},up={0,0,1}}
    local trace={}
    for step=0,100 do
        local t=step*0.2
        local f=N.sense(nav,t,{8,0,0},axes,{8*t,0,0},t>10)
        if step%25==0 then trace[#trace+1]=N.sigma_3d(f) end
    end
    sigmas[seed]=trace
end
for i=1,#sigmas[1] do assert(math.abs(sigmas[2][i]-sigmas[1][i])<0.005 and math.abs(sigmas[3][i]-sigmas[1][i])<0.005) end
-- Samples at 0, 5, 10 (last GNSS fix), 15 and 20 s.
local g=sigmas[1]
assert(g[3]<0.04 and g[4]>g[3] and g[5]>g[4] and g[4]<0.11 and g[5]>c.max_pose_sigma_m)
print(string.format('PASS pose uncertainty: %.3f m with GNSS, %.3f m after 5 s and %.3f m after 10 s of outage, whatever the unit bias',
    g[3],g[4],g[5]))

-- A pass along the street at constant speed, entering the area with a
-- settled filter; poses come from the filter, never from truth.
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
        local f=N.sense(nav,t/1000,{dir*o.speed,0,0},axes,truth,outage(truth))
        local inside=math.abs(x)<=40
        if inside and not started then started=true;L.begin_pass(s);schedule=L.schedule(t) end
        local cur={t=t,position=truth,body_to_map_xyzw=q}
        if inside and f then
            local e=N.at(f,t/1000)
            local estimate=S.add(N.position(e),o.bias or {0,0,0})
            assert(L.record_pose(s,t,estimate,q,N.sigma_3d(e),'integrated'))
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
local function survey(speed,seed,passes,bias)
    local s=L.new(c.id)
    local nav=N.sensor(seed*101)
    local t=0
    for i=1,passes do
        local east=i%2==1
        t=drive(s,nav,{from=east and -40 or 40,to=east and 40 or -40,speed=speed,t0=t,seed=seed*10+i,
            bias=i==2 and bias or nil})
    end
    return s,L.evaluate(L.process(s),refs)
end

-- The speed window: crawling loses the far half of the outage to pose
-- uncertainty; racing leaves each pass too thin to compare.
for seed=1,4 do
    local _,slow=survey(4,seed,2)
    assert(slow.status=='rejected' and slow.reason=='coverage_limit' and slow.uncertain>0,tostring(slow.reason))
    for _,speed in ipairs({7,9}) do
        local _,ok=survey(speed,seed,2)
        assert(ok.status=='approved',speed..' '..tostring(ok.reason))
        assert(ok.overlap_panels>=c.min_overlap_panels and ok.strip_spread_m<=c.max_strip_spread_m)
        assert(ok.settlement.stars>=3 and ok.settlement.payment<=c.payment)
    end
    local _,fast=survey(12,seed,2)
    assert(fast.status=='rejected' and fast.reason=='overlap_limit' and fast.area_coverage>=c.min_coverage)
end
-- One pass may cover everything, but agreement needs a second pass.
local _,once=survey(7,1,1)
assert(once.status=='rejected' and once.reason=='overlap_limit' and once.overlap_panels==0 and once.area_coverage>=c.min_coverage)
local s7,q7=survey(7,1,2)
print(string.format('PASS speed window: 14 km/h loses %d returns to drift, 25 km/h approved (strips %.3f m on %d panels), 43 km/h too thin to compare; one pass has no overlap',
    select(2,survey(4,1,2)).uncertain,q7.strip_spread_m,q7.overlap_panels))

-- Strip agreement needs no reference geometry: a 20 cm trajectory offset on
-- the return pass shows as disagreement between overlapping passes.
local _,shifted=survey(7,1,2,{0,0.20,0})
assert(shifted.status=='rejected' and shifted.reason=='strip_spread_limit' and shifted.strip_spread_m>0.12,
    tostring(shifted.reason)..' '..tostring(shifted.strip_spread_m))
-- Sigma gating and strip metrics survive a reload; settlement pays once.
local again=L.evaluate(L.process(L.restore(J.encode(s7))),refs)
assert(again.uncertain==q7.uncertain and again.strip_spread_m==q7.strip_spread_m and again.status=='approved')
local settled=L.deliver(s7,refs)
assert(settled.status=='approved' and s7.payment==q7.settlement.payment and L.deliver(s7,refs).status=='already_settled')
print(string.format('PASS strip agreement: a 0.20 m return-pass offset spreads %.3f m (limit %.2f); reload identical; %d stars, %d Coords',
    shifted.strip_spread_m,c.max_strip_spread_m,s7.stars,s7.payment))

-- PLY export: every processed point, in MTA world coordinates to the
-- millimetre, with pass, time, intensity, pose sigma and QC usability.
local mixed=survey(4,1,2)
local product=L.process(mixed)
local text=L.ply(product,c.max_pose_sigma_m)
local header,body=text:match('^(.-end_header\n)(.*)$')
assert(header and header:find('element vertex '..#product.points..'\n',1,true) and header:find('calibration nominal',1,true))
assert(header:find('map frame SAO_DATUM_LOCAL_V1 = world + (500000.000, 7400000.000, 100.000)',1,true))
local n,usable,passes=0,0,{}
for row in body:gmatch('[^\n]+') do
    n=n+1
    local p=product.points[n]
    local x,y,z,i,pass,t,sigma,ok,ret=row:match('^(%S+) (%S+) (%S+) (%d+) (%d+) (%d+) (%S+) ([01]) ([12])$')
    assert(tonumber(ret)==p.return_number)
    local e=S.to_engine(p.enu_m)
    assert(math.abs(tonumber(x)-e[1])<=0.00051 and math.abs(tonumber(y)-e[2])<=0.00051 and math.abs(tonumber(z)-e[3])<=0.00051)
    assert(tonumber(i)==p.intensity and tonumber(pass)==p.pass and tonumber(t)==p.t and math.abs(tonumber(sigma)-p.sigma_m)<=0.00051)
    assert((ok=='1')==(p.sigma_m<=c.max_pose_sigma_m))
    if ok=='1' then usable=usable+1 end
    passes[pass]=true
end
local q4=L.evaluate(product,refs)
assert(n==#product.points and n-usable==q4.uncertain and passes['1'] and passes['2'])
print(string.format('PASS PLY export: %d points, %d flagged unusable as in QC, world coordinates to 1 mm, %d bytes',n,n-usable,#text))
