-- Contract catalog and equipment shop. Pure data plus lookups; no engine API.
-- Panels are synthetic 2 x 2 m facade support areas. Offsets are metres
-- east/north/up from the site anchor, which is set where the player starts the
-- survey. `facing` is the cardinal direction the panel front faces (viewers
-- stand on that side). Obstructions are virtual boxes relative to the anchor.
GSA=GSA or {}
local K={}
GSA.contracts=K
K.training='facade-training-01'
local function panel(id,e,n,u,facing,material) return {id=id,offset={e,n,u},facing=facing,material=material} end
local function box(e1,n1,u1,e2,n2,u2) return {min={e1,n1,u1},max={e2,n2,u2}} end
-- A 1.6 m pavement square at east/north metres from the anchor, with an
-- optional pit: offset from the square centre, size {east, north}, depth.
-- The anchor is the standing player's position, about 1 m above the road
-- (the ped origin), so the road surface is 1 m below it.
local function square(id,east,north,offset,size,depth)
    return {id=id,offset={east,north,-1},size=1.6,
        defect=offset and {offset=offset,size=size,depth=depth} or nil}
end

-- Site centres are approximate open ground in San Andreas (engine metres).
-- Players may start anywhere within `radius`; the layout follows the start
-- point, so small map differences only shift where the panels appear.
K.catalog={
    {id=K.training,title='Facade training',training=true,payment=400,
        brief='Three panels 12 m north of where you start. Loan equipment: every mount and lens.',
        panels={panel('facade-a',-3,12,2,'S'),panel('facade-b',0,12,2,'S'),panel('facade-c',3,12,2,'S')},
        obstructions={box(5.5,5,0,6.5,6,4)},
        max_rmse_m=0.10,min_coverage=0.90,min_valid=0.80},
    {id='lsia-hangar-row',title='LS airport hangar row',payment=600,requires={K.training},
        site={x=1750,y=-2550,radius=40,name='Los Santos International'},
        brief='Four hangar doors facing south. A parked fuel truck hides part of the row.',
        panels={panel('hangar-1',-4.5,12,2,'S'),panel('hangar-2',-1.5,12,2,'S'),
            panel('hangar-3',1.5,12,2,'S'),panel('hangar-4',4.5,12,2,'S')},
        obstructions={box(-0.5,6,0,1.5,7,3)},
        -- Hazardous variant only: acquiring in front of the doors draws a permit check.
        hazard={zone={min={-6,0},max={6,11}},hold_s=10,
            text='Airport security stops you for a permit check.'},
        max_rmse_m=0.10,min_coverage=0.90,min_valid=0.80},
    {id='verdant-street-pair',title='Verdant Meadows street',payment=1200,requires={'lsia-hangar-row'},
        site={x=200,y=2502,radius=40,name='Verdant Meadows airstrip'},
        brief='Facades on both sides of a street. A north-facing handheld camera cannot see the south side.',
        panels={panel('north-1',-3,9,2,'S'),panel('north-2',0,9,2,'S'),panel('north-3',3,9,2,'S'),
            panel('south-1',-3,-9,2,'N'),panel('south-2',0,-9,2,'N'),panel('south-3',3,-9,2,'N')},
        obstructions={},
        hazard={zone={min={-2,-8},max={2,8}},hold_s=10,
            text='A crop duster taxis across the street: hold short.'},
        max_rmse_m=0.10,min_coverage=0.90,min_valid=0.80},
    {id='lva-terminal-frontage',title='LV airport terminal frontage',payment=1600,requires={'verdant-street-pair'},
        site={x=1600,y=1500,radius=40,name='Las Venturas Airport'},
        brief='A long, tall frontage with two pillars in front. Plan a wide pass or a second lens.',
        panels={panel('bay-1',-10,12,3.5,'S'),panel('bay-2',-6,12,3.5,'S'),panel('bay-3',-2,12,3.5,'S'),
            panel('bay-4',2,12,3.5,'S'),panel('bay-5',6,12,3.5,'S'),panel('bay-6',10,12,3.5,'S')},
        obstructions={box(-4.3,7,0,-3.7,7.6,6),box(3.7,7,0,4.3,7.6,6)},
        max_rmse_m=0.10,min_coverage=0.90,min_valid=0.80},
    {id='sfo-overpass-corridor',title='SF airport overpass corridor',payment=2000,requires={'lva-terminal-frontage'},
        site={x=-1300,y=-300,radius=40,name='San Fierro Airport'},
        brief='Poses come from your GNSS/IMU/DMI unit, not ideal truth. A virtual overpass blocks GNSS for 16 m: bridge it with wheel aiding or capture around it.',
        navigation='integrated',max_pose_sigma_m=0.15,
        -- Virtual GNSS outage, east/north metres relative to the anchor.
        gnss_outages={{min={-8,-15},max={8,15}}},
        panels={panel('span-1',-18,8,2,'S'),panel('span-2',-12,8,2,'S'),panel('span-3',-4,8,2,'S'),
            panel('span-4',4,8,2,'S'),panel('span-5',12,8,2,'S'),panel('span-6',18,8,2,'S')},
        obstructions={},
        max_rmse_m=0.10,min_coverage=0.90,min_valid=0.80},
    -- Point-cloud product: a car-mounted transversal profiler, no camera.
    {id='lsia-runway-profiles',title='LSIA crossroads point cloud',payment=2600,requires={'sfo-overpass-corridor'},
        product='pointcloud',platform='car',
        site={x=1500,y=-2490,radius=40,name='LS airport west runway'},
        brief='Profile both sides of a street and a cross street with the roof LiDAR. Fast passes thin the points; cross-street facades need their own pass.',
        panels={panel('main-n1',-16,9,2,'S'),panel('main-n2',-10,9,2,'S'),panel('main-n3',10,9,2,'S'),panel('main-n4',16,9,2,'S'),
            panel('main-s1',-16,-9,2,'N'),panel('main-s2',-10,-9,2,'N'),panel('main-s3',10,-9,2,'N'),panel('main-s4',16,-9,2,'N'),
            panel('cross-w1',-8,18,2,'E'),panel('cross-w2',-8,26,2,'E'),panel('cross-e1',8,18,2,'W'),panel('cross-e2',8,26,2,'W')},
        obstructions={},
        min_density_per_m2=8,max_plane_rmse_m=0.05,min_coverage=0.90,
        -- Advice only (about 40 km/h); QC reads density, never speed.
        max_speed_hint_mps=11},
    -- Calibration field: declared control planes at several ranges, heights and
    -- orientations. The product is an estimated profiler calibration.
    {id='verdant-calibration-field',title='Profiler calibration field',payment=500,requires={'lsia-runway-profiles'},
        product='calibration',platform='car',
        site={x=380,y=2502,radius=40,name='Verdant Meadows runway'},
        brief='Calibrate the profiler on angled control panels. Drive at least three passes along the field, at two different speeds and in both directions; the last pass checks the result.',
        panels={panel('cal-n1',-20,8,2,'SE'),panel('cal-n2',-12,13,5,'SW'),panel('cal-n3',-4,8,6,'S'),
            panel('cal-n4',4,13,2,'SE'),panel('cal-n5',12,8,5,'SW'),
            panel('cal-s1',-16,-8,5,'NE'),panel('cal-s2',-8,-13,2,'NW'),panel('cal-s3',0,-8,6,'N'),
            panel('cal-s4',8,-13,5,'NE'),panel('cal-s5',16,-8,2,'NW')},
        obstructions={},min_coverage=0,max_speed_hint_mps=11},
    -- Angled facades turn along-track mounting errors into plane residuals.
    {id='lva-sawtooth-frontage',title='LV cargo sawtooth frontage',payment=3200,requires={'verdant-calibration-field'},
        product='pointcloud',platform='car',
        site={x=1500,y=1250,radius=40,name='LV airport cargo apron'},
        brief='Angled facades on both sides of the road. Boresight, lever-arm and timing errors now show as plane residuals: calibrate the profiler first.',
        panels={panel('saw-n1',-15,9,2,'SE'),panel('saw-n2',-9,9,2,'SW'),panel('saw-n3',-3,9,2,'SE'),
            panel('saw-n4',3,9,2,'SW'),panel('saw-n5',9,9,2,'SE'),panel('saw-n6',15,9,2,'SW'),
            panel('saw-s1',-15,-9,2,'NE'),panel('saw-s2',-9,-9,2,'NW'),panel('saw-s3',-3,-9,2,'NE'),
            panel('saw-s4',3,-9,2,'NW'),panel('saw-s5',9,-9,2,'NE'),panel('saw-s6',15,-9,2,'NW')},
        obstructions={},
        min_density_per_m2=8,max_plane_rmse_m=0.03,min_coverage=0.90,max_speed_hint_mps=9},
    -- Integrated trajectory under a GNSS outage. Angled panels show along-track
    -- drift; panels scanned on two passes show how far the passes disagree.
    {id='lsia-underpass-strips',title='LSIA underpass point cloud',payment=3600,requires={'lva-sawtooth-frontage'},
        product='pointcloud',platform='car',navigation='integrated',
        site={x=1900,y=-2490,radius=40,name='LS airport east runway'},
        brief='A virtual underpass blocks GNSS over the middle 40 m. Pose uncertainty grows with every second inside: returns from poses past 9 cm are unusable, so do not crawl through. Drive both ways; overlapping passes must agree.',
        gnss_outages={{min={-20,-14},max={20,14}}},
        panels={panel('tun-n1',-28,9,2,'SE'),panel('tun-n2',-12,9,2,'SW'),panel('tun-n3',0,9,2,'SE'),
            panel('tun-n4',12,9,2,'SW'),panel('tun-n5',28,9,2,'SE'),
            panel('tun-s1',-28,-9,2,'NE'),panel('tun-s2',-12,-9,2,'NW'),panel('tun-s3',0,-9,2,'NE'),
            panel('tun-s4',12,-9,2,'NW'),panel('tun-s5',28,-9,2,'NE')},
        obstructions={},
        min_density_per_m2=8,max_plane_rmse_m=0.07,min_coverage=0.90,max_speed_hint_mps=9,
        max_pose_sigma_m=0.09,max_strip_spread_m=0.10,min_overlap_panels=4},
    -- Pavement inspection: the profiler's downward beams sample the road. The
    -- product is a defect inventory: which squares hold a pit, and how deep.
    {id='lsia-apron-pavement',title='LSIA apron pavement inspection',payment=2400,requires={'lsia-underpass-strips'},
        product='pavement',platform='car',
        site={x=1800,y=-2593,radius=40,name='LS airport south runway'},
        brief='Eight marked squares on two lanes, some with potholes. Report which hold a defect and how deep. The profiler samples the road once per line: drive slowly enough to land several lines in the smallest pit.',
        panels={},obstructions={},
        squares={square('sq-1',-21,1.75,{0,0},{0.8,0.6},0.05),square('sq-2',-15,-1.75),
            square('sq-3',-9,1.75,{0.2,-0.1},{0.5,0.5},0.03),square('sq-4',-3,-1.75,{-0.1,0},{1.0,0.7},0.08),
            square('sq-5',3,1.75),square('sq-6',9,-1.75,{0,0.2},{0.6,0.4},0.04),
            square('sq-7',15,1.75,{0.1,0},{0.7,0.9},0.025),square('sq-8',21,-1.75)},
        min_square_returns=80,max_line_spacing_m=0.25,min_defect_cells=3,defect_threshold_m=0.012,
        max_depth_rmse_m=0.01,min_coverage=1,max_speed_hint_mps=5},
    -- Dense fog (visibility about 40 m, extinction 3.9/V) and dark, wet
    -- facades: the received signal falls below detection at range.
    {id='sf-fog-warehouses',title='SF docks warehouses in fog',payment=2800,requires={'lsia-apron-pavement'},
        product='pointcloud',platform='car',
        site={x=-1700,y=40,radius=40,name='San Fierro docks'},
        brief='Dense fog and dark, wet warehouse fronts on the north side. Fog weakens every echo twice, out and back; dark walls return little to begin with. Drive close to the dark side.',
        fog={extinction_per_m=0.1,visibility_m=40},
        panels={panel('dock-n1',-16,10,2,'S','dark'),panel('dock-n2',-8,10,2,'S','dark'),panel('dock-n3',0,10,2,'S','dark'),
            panel('dock-n4',8,10,2,'S','dark'),panel('dock-n5',16,10,2,'S','dark'),
            panel('dock-s1',-16,-10,2,'N'),panel('dock-s2',-8,-10,2,'N'),panel('dock-s3',0,-10,2,'N'),
            panel('dock-s4',8,-10,2,'N'),panel('dock-s5',16,-10,2,'N')},
        obstructions={},
        min_density_per_m2=8,max_plane_rmse_m=0.05,min_coverage=0.90,max_speed_hint_mps=8},
    -- No correction network: live fixes are autonomous (about a metre off).
    -- A base logging on the survey mark before and during the passes lets
    -- processing correct the fixes (PPK).
    {id='fc-ppk-storefronts',title='Fort Carson storefronts (PPK)',payment=3400,requires={'sf-fog-warehouses'},
        product='pointcloud',platform='car',navigation='integrated',gnss='autonomous',
        site={x=-180,y=1140,radius=40,name='Fort Carson main street'},
        brief='No RTK network out here: live fixes are only good to about a metre. Set up the GNSS base on the survey mark on foot (/gsabase) before you drive. It logs while you scan, and processing corrects every fix it can pair with a base epoch.',
        base_mark={-30,-5,-1},
        panels={panel('fc-n1',-15,9,2,'S'),panel('fc-n2',-5,9,2,'S'),panel('fc-n3',5,9,2,'S'),panel('fc-n4',15,9,2,'S'),
            panel('fc-s1',-15,-9,2,'N'),panel('fc-s2',-5,-9,2,'N'),panel('fc-s3',5,-9,2,'N'),panel('fc-s4',15,-9,2,'N')},
        obstructions={},
        min_density_per_m2=8,max_plane_rmse_m=0.05,min_coverage=0.90,max_speed_hint_mps=9,max_pose_sigma_m=0.09},
}
K.by_id={}
for _,c in ipairs(K.catalog) do
    assert(not K.by_id[c.id],'duplicate contract')
    K.by_id[c.id]=c
    c.ids={}
    for _,p in ipairs(c.panels) do c.ids[#c.ids+1]=p.id end
    for _,q in ipairs(c.squares or {}) do c.ids[#c.ids+1]=q.id end
end


-- Equipment item ids match platform profile names and lens calibration ids;
-- nav-unit enables integrated navigation on contracts that require it.
K.equipment={
    {id='bicycle',kind='platform',name='Bicycle camera mount',price=300},
    {id='car',kind='platform',name='Car roof camera mount',price=800},
    {id='wide-v1',kind='lens',name='Wide lens (106 deg)',price=500},
    {id='nav-unit',kind='navigation',name='GNSS/IMU/DMI navigation unit',price=900},
    {id='profiler',kind='lidar',name='Roof LiDAR profiler (car)',price=1500},
    {id='gnss-base',kind='base',name='Portable GNSS base receiver',price=1200},
}
K.item={}
for _,e in ipairs(K.equipment) do K.item[e.id]=e end

function K.get(id) return K.by_id[id] end

-- SCI-04 settlement. Each quantitative metric {value, limit, excellent} is
-- normalised between its limit and an excellent value, clipped to [0,1] and
-- averaged; predicates only gate approval. Approved products earn 3-5 stars
-- and floor(base*(0.8+0.2q)) Coords.
function K.margin(metrics)
    if #metrics==0 then return 0 end
    local sum=0
    for _,m in ipairs(metrics) do
        sum=sum+math.max(0,math.min(1,(m.value-m.limit)/(m.excellent-m.limit)))
    end
    return sum/#metrics
end
function K.settlement(contract,metrics)
    local q=K.margin(metrics)
    return {quality_margin=q,stars=3+math.floor(2*q+1e-9),payment=math.floor(contract.payment*(0.8+0.2*q)+1e-9)}
end
-- A recorded payment must be reachable for its contract and star count.
-- Records from before star ratings (stars nil) were paid the full base.
function K.valid_payment(contract,payment,stars)
    if type(payment)~='number' or payment%1~=0 then return false end
    if stars==nil then return payment==contract.payment end
    if type(stars)~='number' or stars%1~=0 or stars<3 or stars>5 then return false end
    -- Five stars needs q=1 (full base); otherwise q lies in [(stars-3)/2, (stars-2)/2).
    if stars==5 then return payment==contract.payment end
    local lo=math.floor(contract.payment*(0.8+0.1*(stars-3))+1e-9)
    local hi=math.ceil(contract.payment*(0.8+0.1*(stars-2))-1e-9)-1
    return payment>=lo and payment<=hi
end
