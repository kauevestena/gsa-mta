-- Fog and dark facades (MMS-05): the received signal is reflectivity x
-- incidence x range falloff x two-way transmission exp(-2 sigma r), and no
-- return is recorded below the detection threshold. Fog also adds weak
-- droplet echoes close to the sensor, never on the facades.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration'}) do
    dofile(root..'/core/'..p..'.lua')
end
local L,K,S,P,N=GSA.lidar,GSA.contracts,GSA.science,GSA.platform,GSA.navigation
local anchor={500000,7400000,100}
local c=K.get('sf-fog-warehouses')
assert(c and c.fog and c.requires[1]=='lsia-apron-pavement')
local refs={}
for _,p in ipairs(c.panels) do refs[p.id]=S.add(anchor,p.offset) end

-- One beam square to a facade at a given range, through the real scan.
local function square(material,range,extinction,rng)
    local contract={panels={{id='x',offset={0,range,1.6},facing='S',material=material}},obstructions={},
        fog=extinction>0 and {extinction_per_m=extinction,visibility_m=3.9/extinction} or nil}
    local targets=L.targets(contract,anchor)
    local q=L.body_to_map(P.body_rotation(0,0,270))
    local hits=L.scan({position=S.add(anchor,{0,0,0}),body_to_map_xyzw=q},targets,rng)
    for _,r in ipairs(hits) do if r[2]>=0.9*range*1000 then return r end end
    return nil,#hits
end
-- Dry: unchanged intensities, dark walls still visible at 10 m.
local dryConcrete=assert(square('concrete',10,0))
local dryDark=assert(square('dark',10,0))
-- (The beam nearest the normal is within half a degree of it.)
assert(math.abs(dryConcrete[3]-255*0.6)<=2 and math.abs(dryDark[3]-255*L.materials.dark)<=1,dryConcrete[3])
-- Fog: two-way loss exp(-2 x 0.1 x 5) at 5 m; dark lost at 10 m, kept at 5 m.
local fogNear=assert(square('dark',5,0.1))
assert(math.abs(fogNear[3]-255*L.materials.dark*math.exp(-1))<=1)
assert(square('dark',10,0.1)==nil)
assert(L.materials.dark*math.exp(-2)<L.detection_min and L.materials.dark*math.exp(-1)>=L.detection_min)
-- Concrete survives fog to about 18 m, not to the dry 40 m.
assert(square('concrete',18,0.1) and not square('concrete',20,0.1) and square('concrete',35,0))
print(string.format('PASS echo budget: dark wall %d/255 dry at 10 m, %d/255 at 5 m in fog, lost at 10 m; concrete reaches 18 m in fog',
    dryDark[3],fogNear[3]))

-- Droplet echoes need the rng (the deterministic scan has none), stay within
-- 2 m and are faint; in dry air there are none at all.
local q=L.body_to_map(P.body_rotation(0,0,270))
local pose={position=S.add(anchor,{0,0,0.6}),body_to_map_xyzw=q}
local fogged=L.targets(c,anchor)
local function clutter(targets,rng)
    local n=0
    for _=1,40 do
        for _,r in ipairs(L.scan(pose,targets,rng)) do
            if r[2]<=2000 then assert(r[3]<=4 and r[2]>=500);n=n+1 end
        end
    end
    return n
end
local dry=L.targets(K.get('lsia-hangar-row'),anchor)
assert(clutter(fogged,nil)==0 and clutter(dry,N.rng(5))==0)
local droplets=clutter(fogged,N.rng(5))
local expected=40*L.profiler.beams*c.fog.extinction_per_m*L.clutter_per_extinction
assert(droplets>0.6*expected and droplets<1.4*expected,droplets)
print(string.format('PASS fog clutter: %d droplet echoes in 40 lines (expected about %d), none dry or without noise',
    droplets,math.floor(expected+0.5)))

-- The contract: a pass down the middle of the street sees the concrete side
-- but loses every dark facade; a pass a few metres toward the dark side
-- covers both. Speed does not rescue the centre line.
local function drive(n,speed,seed)
    local s=L.new(c.id)
    local targets=L.targets(c,anchor)
    local rot=L.body_to_map(P.body_rotation(0,0,270))
    local duration=52/speed*1000
    local schedule,last,t=L.schedule(0),nil,0
    local rng=N.rng(seed)
    L.begin_pass(s)
    while true do
        local cur={t=t,position=S.add(anchor,{-26+52*math.min(1,t/duration),n,0.6}),body_to_map_xyzw=rot}
        L.record_pose(s,t,cur.position,rot,0,'ideal')
        for _,lt in ipairs(L.due(schedule,t)) do
            local at=L.pose_at(last,cur,lt)
            if at then assert(L.record(s,lt,L.scan(at,targets,rng))) else L.drop(s,1) end
        end
        last=cur
        if t>=duration then break end
        t=math.min(math.ceil(duration),t+200)
    end
    return L.evaluate(L.process(s),refs)
end
local function darkCells(q)
    local n=0
    for id,cells in pairs(q.covered_cells) do if id:find('dock%-n') then n=n+#cells end end
    return n
end
for seed=1,3 do
    for _,speed in ipairs({4,8}) do
        local centre=drive(0,speed,seed)
        assert(centre.status=='rejected' and centre.reason=='coverage_limit' and darkCells(centre)==0,tostring(centre.reason))
    end
    for _,n in ipairs({3,5}) do
        local ok=drive(n,6,seed)
        assert(ok.status=='approved' and darkCells(ok)==20,n..' '..tostring(ok.reason))
        assert(ok.settlement.payment<=c.payment and ok.settlement.stars>=3)
    end
end
local centre,near=drive(0,6,1),drive(4,6,1)
c.fog=nil
local clear=drive(0,6,1)
assert(clear.status=='approved' and darkCells(clear)==20)
print(string.format('PASS fog contract: centre line %d/20 dark cells, 4 m toward them %d/20 (%d stars); the same centre line in clear air %d/20',
    darkCells(centre),darkCells(near),near.settlement.stars,darkCells(clear)))
