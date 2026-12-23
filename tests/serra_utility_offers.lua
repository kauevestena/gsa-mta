GSA={}
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/serra_utility_offers.lua')
local function read(path)
    local f=assert(io.open(path,'rb'))
    local d=GSA.codec.decode(f:read('*a'));f:close();return d
end
local f=read('tests/fixtures/proc-energia-offers.json')
local g=GSA.serra_utility_offers.generate
for _,r in ipairs(f.offers) do
    local s=g(tostring(r.seed))
    assert(s.id==r.id and s.variant==r.variant and s.area_id==r.area_id)
    assert(s.level==r.minimum_platform_level and s.storage==r.storage_units)
    assert(s.route_estimate_seconds==r.route_estimate_seconds and s.coords==r.base_coords and s.xp==r.base_xp and s.client_reputation==r.client_reputation)
    for i,id in ipairs(r.target_ids) do assert(s.ids[i]==id:sub(-2)) end
    assert(#s.ids==#r.target_ids)
end
local w=read('tests/fixtures/serra-utility-seed-witness.json')
assert(w.source_revision==f.source_revision and #w.cases==111)
for _,r in ipairs(w.cases) do
    local s=assert(g(r.seed))
    assert(s.seed==r.seed and s.variant==r.variant and s.coords==r.coords and s.xp==r.xp and #s.ids==#r.ids,r.seed)
    assert(table.concat(s.ids,',')==table.concat(r.ids,','),r.seed)
    local second=g(r.seed)
    s.ids[1]='broken'
    assert(second.ids[1]==r.ids[1])
end
for _,invalid in ipairs({'','00','-1','+1','1.0','1e3',' 1','18446744073709551616','999999999999999999999',1}) do
    assert(not g(invalid))
end
print('GSA_MTA_ORIGINAL_SERRA_SEED_WITNESS_PASS 119')
