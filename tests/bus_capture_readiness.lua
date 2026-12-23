GSA={}
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/bus_lane.lua')
dofile('resources/gsa/core/bus_capture_readiness.lua')
local f=assert(io.open('tests/fixtures/hist-05-capture-readiness.json','rb'))
local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==15)
for _,r in ipairs(fixture.cases) do
    local before=GSA.codec.encode(r)
    local ok,why,budget=GSA.bus_capture_readiness.check(r)
    assert(ok==(r.expected=='ready') and why==r.expected and (not ok or budget==6),r.id)
    assert(before==GSA.codec.encode(r),'preflight mutated its input')
end
local s=fixture.cases[1]
s.used_storage_units=0/0
assert(select(2,GSA.bus_capture_readiness.check(s))=='invalid_capture_readiness')
s.used_storage_units=-1
assert(select(2,GSA.bus_capture_readiness.check(s))=='invalid_capture_readiness')
s.used_storage_units=1594
s.observed_navigation=nil
assert(select(2,GSA.bus_capture_readiness.check(s))=='invalid_capture_readiness')
print('GSA_MTA_ORIGINAL_BUS_CAPTURE_READINESS_PASS 15')
