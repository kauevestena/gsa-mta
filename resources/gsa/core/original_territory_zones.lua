-- Original GSA source rectangle membership, not placement on the MTA map.
-- Shared gsa-spec 0e3e7653825d908e499fe9e9bad83d1b790ae6ea.
GSA = GSA or {}
local Z={}
GSA.originalTerritoryZones=Z
local rows={
    {"zone_old_center_ring","old_center","mapa_velho",500320,7400320,500820,7400820},
    {"zone_old_center_marco","old_center","marco_torto",500040,7400420,500300,7400820},
    {"zone_port_cimento","port","cimento",500040,7401040,500480,7401520},
    {"zone_port_mapafacil","port","mapafacil",500500,7401040,500980,7401960},
    {"zone_waterfront_terra_plana","waterfront","terra_plana",501040,7400040,501500,7400500},
    {"zone_waterfront_marco","waterfront","marco_torto",501520,7400120,501960,7400920},
    {"zone_hills_cimento","hills","cimento",501050,7401050,501500,7401500},
    {"zone_hills_terra_plana","hills","terra_plana",501520,7401050,501960,7401900},
    {"zone_serra_cimento","serra","cimento",501050,7401050,501480,7401480},
    {"zone_serra_terra_plana","serra","terra_plana",501520,7401050,501960,7401520},
    {"zone_serra_divisas_marco","serra","marco_torto",501280,7401540,501940,7401940},
    {"zone_serra_tunnel_mafia","serra","mapa_velho",501020,7401680,501260,7401960},
    {"zone_serra_ridge_mapafacil","serra","mapafacil",501020,7401490,501270,7401670},
}
local function valid_id(s) return type(s)=='string' and s:find('%S')~=nil end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function copy(row)
    return {zone_id=row[1],region_id=row[2],faction_id=row[3],
        bounds_enu_m={row[4],row[5],row[6],row[7]}}
end
-- The region is an explicit authoritative input. Coordinates alone cannot
-- distinguish source Hills from source Serra. Return all matches in source order.
function Z.find(region,east,north)
    if not valid_id(region) or not finite(east) or not finite(north) then return nil end
    local found={}
    for _,r in ipairs(rows) do
        if r[2]==region and east>=r[4] and east<=r[6] and north>=r[5] and north<=r[7] then
            found[#found+1]=copy(r)
        end
    end
    return found
end
-- Read-only planning projection. A region ID does not grant access.
function Z.planning(visible)
    if type(visible)~='table' then return nil end
    local admitted={}
    local n=0
    for _,region in ipairs(visible) do
        if not valid_id(region) then return nil end
        admitted[region]=true;n=n+1
    end
    for key in pairs(visible) do
        if not finite(key) or key%1~=0 or key<1 or key>n then return nil end
    end
    local result={}
    for _,r in ipairs(rows) do
        if admitted[r[2]] then result[#result+1]=copy(r) end
    end
    return result
end
