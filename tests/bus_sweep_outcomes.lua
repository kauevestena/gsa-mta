GSA={}
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/bus_lane.lua')
dofile('resources/gsa/core/bus_sweep_outcomes.lua')
local f=assert(io.open('tests/fixtures/hist-05-original-sweep-outcomes.json','rb'))
local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==7)
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
for _,r in ipairs(fixture.cases) do
    local before=GSA.codec.encode(r)
    local actual=assert(GSA.bus_sweep_outcomes.reduce(r.tick,r.attempts))
    assert(equal(actual,r.expected),r.id)
    assert(before==GSA.codec.encode(r),'reducer modified its input')
end
local r=fixture.cases[2]
r.attempts.front.quality_passed=nil
assert(select(2,GSA.bus_sweep_outcomes.reduce(r.tick,r.attempts))=='missing_face_outcome')
r.attempts.front.quality_passed=true
r.attempts.front.feature_ids={false}
assert(select(2,GSA.bus_sweep_outcomes.reduce(r.tick,r.attempts))=='missing_face_outcome')
r.attempts.front.feature_ids={'bus_stop_port_01'}
r.attempts.unknown={}
assert(select(2,GSA.bus_sweep_outcomes.reduce(r.tick,r.attempts))=='unknown_panorama_face')
assert(select(2,GSA.bus_sweep_outcomes.reduce(0/0,r.attempts))=='invalid_sweep_outcomes')
print('GSA_MTA_ORIGINAL_BUS_SWEEP_OUTCOMES_PASS 7')

