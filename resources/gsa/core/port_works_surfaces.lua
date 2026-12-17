-- Dedicated Ghost Construction scan surfaces from the original GSA scene.
-- This is a numerical reference, not the full city collision world.
GSA = GSA or {}
local W = {}
GSA.port_works_surfaces = W

local west, south, size, datum = 500220, 7401360, 100, 99.575
local center_e, center_n = west+size/2, south+size/2
local capture_range_m = 6
local surfaces = {}
local function box(id,e,n,u,x,y,z)
    surfaces[#surfaces+1] = {id=id,kind='box',
        min={e-x/2,n-y/2,u-z/2},max={e+x/2,n+y/2,u+z/2}}
end

-- Scan mask includes the Port deck and dedicated check panels. Visual road
-- overlays, lane markings, field pads and the foundation are not colliders.
box('PortLidarDeck',500500,7401500,99.45,1000,1000,.25)
for _,p in ipairs({
    {'south',center_e,south,.04}, {'east',west+size,center_n,.08},
    {'north',center_e,south+size,.12}, {'west',west,center_n,.06}
}) do
    box('WorksPanel_'..p[1],p[2],p[3],datum+p[4]/2,2,2,p[4])
end

-- These authored worksite obstacles use the included world collision layer.
for _,n in ipairs({-19,19}) do
    for e=-21,21,14 do
        box(string.format('WorksColumn_%d_%d',e,n),center_e+e,center_n+n,103,1.1,1.1,6)
    end
end
box('WorksUnfinishedDeck',center_e,center_n,105.9,48,17,.45)

function W.cast(origin_enu,direction_enu,sensor_range_m)
    assert(type(sensor_range_m)=='number' and sensor_range_m>0 and sensor_range_m<math.huge,
        'invalid worksite sensor range')
    return GSA.lidar.first_surface_hit(origin_enu,direction_enu,surfaces,math.min(capture_range_m,sensor_range_m))
end
