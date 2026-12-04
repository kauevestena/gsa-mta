-- Contract catalog and equipment shop. Pure data plus lookups; no engine API.
-- Panels are synthetic 2 x 2 m facade support areas. Offsets are metres
-- east/north/up from the site anchor, which is set where the player starts the
-- survey. `facing` is the cardinal direction the panel front faces (viewers
-- stand on that side). Obstructions are virtual boxes relative to the anchor.
GSA=GSA or {}
local K={}
GSA.contracts=K
K.training='facade-training-01'
local function panel(id,e,n,u,facing) return {id=id,offset={e,n,u},facing=facing} end
local function box(e1,n1,u1,e2,n2,u2) return {min={e1,n1,u1},max={e2,n2,u2}} end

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
        max_rmse_m=0.10,min_coverage=0.90,min_valid=0.80},
    {id='verdant-street-pair',title='Verdant Meadows street',payment=1200,requires={'lsia-hangar-row'},
        site={x=200,y=2502,radius=40,name='Verdant Meadows airstrip'},
        brief='Facades on both sides of a street. A north-facing handheld camera cannot see the south side.',
        panels={panel('north-1',-3,9,2,'S'),panel('north-2',0,9,2,'S'),panel('north-3',3,9,2,'S'),
            panel('south-1',-3,-9,2,'N'),panel('south-2',0,-9,2,'N'),panel('south-3',3,-9,2,'N')},
        obstructions={},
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
}
K.by_id={}
for _,c in ipairs(K.catalog) do
    assert(not K.by_id[c.id],'duplicate contract')
    K.by_id[c.id]=c
    c.ids={}
    for _,p in ipairs(c.panels) do c.ids[#c.ids+1]=p.id end
end

-- Equipment item ids match platform profile names and lens calibration ids;
-- nav-unit enables integrated navigation on contracts that require it.
K.equipment={
    {id='bicycle',kind='platform',name='Bicycle camera mount',price=300},
    {id='car',kind='platform',name='Car roof camera mount',price=800},
    {id='wide-v1',kind='lens',name='Wide lens (106 deg)',price=500},
    {id='nav-unit',kind='navigation',name='GNSS/IMU/DMI navigation unit',price=900},
    {id='profiler',kind='lidar',name='Roof LiDAR profiler (car)',price=1500},
}
K.item={}
for _,e in ipairs(K.equipment) do K.item[e.id]=e end

function K.get(id) return K.by_id[id] end
