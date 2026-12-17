local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/port_works_review.lua')
local J, W = GSA.codec, GSA.port_works_review

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end

local fixture, truth = read(inputs), read(expected)
assert(fixture.suite == 'hist-10-works-office-density/0.1.0' and truth.suite == fixture.suite)
local samples = {}
for i, p in ipairs(fixture.samples) do
    samples[i] = {id=p.id, east=p.enu_m[1], north=p.enu_m[2], up=p.enu_m[3], time_s=p.time_s, number=p.return_number}
end
local selected = assert(W.unique_office_samples(samples))
local ids = {}
for i, p in ipairs(selected) do ids[i] = p.id end
local g = fixture.repeated_group
for i = 0, g.count - 1 do
    samples[#samples + 1] = {id=g.first_id+i, east=g.enu_m[1], north=g.enu_m[2], up=g.enu_m[3],
        time_s=g.first_time_s+i*.01, number=1}
end
local before = J.encode(samples)
local result = assert(W.office_density(samples))
assert(J.encode(result.covered_by_side) == '[1,0,0,0]' and J.encode(result.total_by_side) == '[100,100,100,100]')
result.covered_by_side, result.total_by_side = nil, nil
result.kept_leading_ids = ids
assert(J.encode(result) == J.encode(truth.expected) and J.encode(samples) == before)
samples[#samples] = nil
local edge = assert(W.office_density(samples))
assert(edge.cells['south:0:0'] == 20 and edge.covered_cells == 1)
samples[#samples] = nil
edge = assert(W.office_density(samples))
assert(edge.cells['south:0:0'] == 19 and edge.covered_cells == 0)
assert(#assert(W.unique_office_samples({samples[1],samples[2],samples[3]})) == 1)
assert(#assert(W.unique_office_samples({samples[1],samples[3],samples[2]})) == 2)
local function at(id, time)
    return {id=id, time_s=time, east=500220, north=7401358, up=99.575, number=1}
end
local a,b,c = at(47, .5e-9), at(48, 0), at(49, 1.5e-9)
local ties = assert(W.unique_office_samples({a,b,c,at(50,2e-9)}))
assert(#ties == 2 and ties[1] == a and ties[2] == c)
local empty = assert(W.office_density({}))
assert(empty.total_cells==400 and empty.covered_cells==0 and empty.scientific_count==0)
assert(W.office_density({a,at(51, math.huge)})==nil)
assert(W.office_density({a,at(51, 1e100)})==nil)
print('GSA_MTA_PORT_WORKS_OFFICE_DENSITY_PASS original cell membership, duplicate order and 19/20 threshold')
