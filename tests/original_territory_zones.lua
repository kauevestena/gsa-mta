local resource,source=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_territory_zones.lua')
local file=assert(io.open(source,'rb'))
local fixture=GSA.codec.decode(file:read('*a'));file:close()
local Z=GSA.originalTerritoryZones
assert(fixture.scope=='original_region_filtered_zone_membership_only')
assert(fixture.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a' and fixture.source.blob=='5541f92d766a5f6a7485dcb22b16a40527af2a10')
assert(#fixture.zones==13 and #fixture.probes==17)
local function ids(rows)
    local result={}
    for i,r in ipairs(rows) do result[i]=r.zone_id end
    return result
end
local function exact(a,b) assert(GSA.codec.encode(a)==GSA.codec.encode(b)) end
local all=assert(Z.planning({'old_center','port','waterfront','hills','serra'}))
exact(all,fixture.zones)
for _,p in ipairs(fixture.probes) do
    exact(ids(assert(Z.find(p.region_id,p.east_m,p.north_m))),p.zone_ids)
end
local function has(rows,id)
    for _,r in ipairs(rows) do if r.zone_id==id then return true end end
    return false
end
for _,r in ipairs(fixture.zones) do
    local a,b,c,d=r.bounds_enu_m[1],r.bounds_enu_m[2],r.bounds_enu_m[3],r.bounds_enu_m[4]
    for _,p in ipairs({{a,b},{a,d},{c,b},{c,d}}) do
        assert(has(assert(Z.find(r.region_id,p[1],p[2])),r.zone_id))
    end
    for _,p in ipairs({{a-.01,b},{c+.01,d},{a,b-.01},{c,d+.01}}) do
        assert(not has(assert(Z.find(r.region_id,p[1],p[2])),r.zone_id))
    end
end
local overlap_hills=assert(Z.find('hills',501100,7401100))
local overlap_serra=assert(Z.find('serra',501100,7401100))
assert(overlap_hills[1].zone_id~=overlap_serra[1].zone_id)
assert(#Z.find('Hills',501100,7401100)==0)
local only_serra={}
for _,r in ipairs(fixture.zones) do if r.region_id=='serra' then only_serra[#only_serra+1]=r end end
exact(Z.planning({'serra','serra','not_a_region'}),only_serra)
all[1].bounds_enu_m[1]=0;all[1].zone_id='modified'
exact(Z.planning({'old_center','port','waterfront','hills','serra'}),fixture.zones)
assert(Z.find(nil,1,2)==nil and Z.find(' ',1,2)==nil and Z.find('serra',0/0,2)==nil
    and Z.find('serra',1,math.huge)==nil and Z.find('serra','1',2)==nil)
assert(Z.planning({[2]='serra'})==nil and Z.planning({'serra',false})==nil
    and Z.planning(nil)==nil and #Z.planning({})==0)
print('GSA_MTA_ORIGINAL_TERRITORY_ZONES_PASS 13 17 104')
