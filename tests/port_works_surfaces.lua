local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','port_works_surfaces'}) do
    dofile(root..'/core/'..m..'.lua')
end
local W=GSA.port_works_surfaces
local function witness(origin,direction,range,id,distance,normal)
    local h=assert(W.cast(origin,direction,range),id)
    assert(h.surface_id==id,tostring(h.surface_id)..' != '..id)
    assert(math.abs(h.distance_m-distance)<1e-8,'wrong range for '..id)
    for i=1,3 do assert(h.normal_enu[i]==normal[i]) end
end

for _,p in ipairs({
    {'south',500270,7401360,.04}, {'east',500320,7401410,.08},
    {'north',500270,7401460,.12}, {'west',500220,7401410,.06}
}) do
    witness({p[2],p[3],102},{0,0,-2},50,'WorksPanel_'..p[1],102-99.575-p[4],{0,0,1})
    witness({p[2]+1.01,p[3],102},{0,0,-1},50,'PortLidarDeck',102-99.575,{0,0,1})
end
-- Transfer pads, paint, and the foundation overlay never occlude the deck.
witness({500327,7401360,102},{0,0,-1},50,'PortLidarDeck',2.425,{0,0,1})
witness({500213,7401460,102},{0,0,-1},50,'PortLidarDeck',2.425,{0,0,1})
witness({500270,7401362.5,102},{0,0,-1},50,'PortLidarDeck',2.425,{0,0,1})
witness({500270,7401410,102},{0,0,-1},50,'PortLidarDeck',2.425,{0,0,1})
witness({500270,7401410,102},{0,0,1},50,'WorksUnfinishedDeck',3.675,{0,0,-1})
witness({500245,7401391,103},{1,0,0},50,'WorksColumn_-21_-19',3.45,{-1,0,0})
witness({500289,7401429,103},{1,0,0},50,'WorksColumn_21_19',1.45,{-1,0,0})
-- Distinguish the scene cutoff from a shorter scanner limit.
witness({500245,7401365,105.575},{0,0,-1},50,'PortLidarDeck',6,{0,0,1})
assert(W.cast({500245,7401365,105.57501},{0,0,-1},50)==nil)
assert(W.cast({500245,7401365,105.575},{0,0,-1},5.999)==nil)
assert(not pcall(W.cast,{500245,7401365,105},{0,0,0},50))
print('GSA_MTA_PORT_WORKS_SURFACES_PASS dedicated surfaces and six-metre gates')
