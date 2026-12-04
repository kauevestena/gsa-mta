-- Pavement inspection: ground returns, pit geometry, the defect inventory and
-- its QC against reference pits that the estimator never reads.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration','pavement'}) do
    dofile(root..'/core/'..p..'.lua')
end
local L,K,S,P,N,V,B,J=GSA.lidar,GSA.contracts,GSA.science,GSA.platform,GSA.navigation,GSA.pavement,GSA.calibration,GSA.codec
local anchor={500000,7400000,100}
local c=K.get('lsia-apron-pavement')
local refs={}
for _,q in ipairs(c.squares) do refs[q.id]=S.add(anchor,q.offset) end
-- The road is 1 m below the anchor; the car body origin 0.6 m above the road.
local car=-0.4
local function near(a,b,tol) assert(math.abs(a-b)<=(tol or 1e-9),tostring(a)..' != '..tostring(b)) end

-- Geometry: a car over sq-4 (8 cm pit, 1.0 x 0.7 m, centred 0.1 m west of
-- the square centre). The sensor is 2.2 m above the road; beam 90 points down.
local targets=L.targets(c,anchor)
local q=L.body_to_map(P.body_rotation(0,0,270))
local function returnsAt(east,north)
    local out={}
    for _,r in ipairs(L.scan({position=S.add(anchor,{east,north,car}),body_to_map_xyzw=q},targets)) do out[r[1]]=r[2] end
    return out
end
local over=returnsAt(-3.1,-1.75)
near(over[90],2280)          -- pit floor: 2.2 m + 0.08 m
local beside=returnsAt(-3.7,-1.75)
near(beside[90],2200)        -- sound asphalt at the square edge
-- Across the 0.7 m pit (beams 81-99 from 2.2 m): the two edge beams would
-- meet a pit wall and give no return; the rest reach the floor, and the
-- beams just outside see the asphalt (2.2 m / cos 10 deg = 2.234 m).
local walls,floor=0,0
for b=81,99 do
    if over[b]==nil then walls=walls+1 else assert(over[b]>2279);floor=floor+1 end
end
assert(walls==2 and over[81]==nil and over[99]==nil and floor==17)
near(over[80],2234);near(over[100],2234)
-- Nothing outside the squares returns.
assert(next(returnsAt(-6,0))==nil)
print(string.format('PASS ground and pit geometry: asphalt 2.200 m, pit floor 2.280 m, %d beams lost to pit walls',walls))

-- Survey passes at constant speed along the centre line.
local truth={math.rad(0.3),math.rad(-0.4),math.rad(0.3),0.05,0.010}
local physical=B.mount(truth,'physical')
local function drive(s,o)
    local heading=L.body_to_map(P.body_rotation(0,0,o.to>o.from and 270 or 90))
    local duration=math.abs(o.to-o.from)/o.speed*1000
    local schedule=L.schedule(o.t0)
    local last,t=nil,o.t0
    local rng=N.rng(o.seed)
    L.begin_pass(s)
    while true do
        local x=o.from+(o.to-o.from)*math.min(1,(t-o.t0)/duration)
        local pos=S.add(anchor,{x,o.north or 0,car})
        local cur={t=t,position=pos,body_to_map_xyzw=heading}
        assert(L.record_pose(s,t,pos,heading,0,'ideal'))
        for _,lt in ipairs(L.due(schedule,t)) do
            local at=L.pose_at(last,cur,lt)
            if at then assert(L.record(s,lt,L.scan(at,targets,rng,o.mount))) else L.drop(s,1) end
        end
        last=cur
        if t-o.t0>=duration then break end
        t=math.min(o.t0+math.ceil(duration),t+200)
    end
    return o.t0+math.ceil(duration)+3000
end
local function survey(passes,calibration)
    local s=L.new(c.id)
    local t=0
    for i,p in ipairs(passes) do
        t=drive(s,{from=p.from or -26,to=p.to or 26,speed=p.speed,north=p.north,t0=t,seed=i*7,mount=p.mount})
    end
    return s,V.evaluate(L.process(s,calibration),refs)
end

-- One slow pass on the centre line: every square sampled, every pit found and
-- measured, sound squares stay sound.
local slow,sq=survey({{speed=4}})
assert(sq.status=='approved' and sq.coverage==1 and #sq.missed==0 and #sq.false_defects==0,tostring(sq.reason))
for i,r in ipairs(sq.squares) do
    local d=c.squares[i].defect
    assert(r.detected==(d~=nil),r.id)
    if d then assert(math.abs(r.depth_m-d.depth)<0.005,r.id..' depth '..r.depth_m) end
    assert(r.line_spacing_m<=c.max_line_spacing_m)
end
assert(sq.depth_rmse_m<0.004 and sq.settlement.stars>=4)
-- Each lane alone also reaches the far lane's squares.
local _,lane=survey({{speed=4,north=1.75,mount=physical}})
assert(lane.status=='approved',tostring(lane.reason))
-- Too fast: lines land more than 0.25 m apart.
local _,fast=survey({{speed=8}})
assert(fast.status=='rejected' and fast.reason=='coverage_limit' and fast.squares[1].line_spacing_m>c.max_line_spacing_m)
print(string.format('PASS inventory: 4 m/s finds all 5 pits (depth RMSE %.4f m) and 3 sound squares; 8 m/s spaces lines %.2f m apart',
    sq.depth_rmse_m,fast.squares[1].line_spacing_m))

-- Two fast passes in opposite directions sample densely enough, but a 0.3 deg
-- roll error tilts the road one way on each pass: with the nominal calibration
-- the surfaces split and a sound square looks pitted. The calibration fixes it.
local two={{speed=8,mount=physical},{from=26,to=-26,speed=8,mount=physical}}
local _,nominal=survey(two)
assert(nominal.status=='rejected' and nominal.reason=='false_defect' and #nominal.false_defects>0,tostring(nominal.reason))
local s2,calibrated=survey(two,physical)
assert(calibrated.status=='approved' and calibrated.coverage==1,tostring(calibrated.reason))
-- Settlement uses the calibration it is given; reload gives the same inventory.
local again=V.evaluate(L.process(L.restore(J.encode(s2)),physical),refs)
assert(again.status=='approved' and again.depth_rmse_m==calibrated.depth_rmse_m)
assert(V.deliver(L.restore(J.encode(s2)),refs).status=='rejected')
local paid=V.deliver(s2,refs,physical)
assert(paid.status=='approved' and s2.settled and s2.payment==calibrated.settlement.payment and V.deliver(s2,refs,physical).status=='already_settled')
print(string.format('PASS calibration matters: two opposite 8 m/s passes show %d false pit(s) nominal, approved calibrated (%d stars, %d Coords)',
    #nominal.false_defects,s2.stars,s2.payment))
