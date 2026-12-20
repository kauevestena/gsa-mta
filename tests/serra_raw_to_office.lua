local resource, folder = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/serra_boundary_pair.lua')
local function read(name)
    local file = assert(io.open(folder .. '/' .. name .. '.json', 'rb'))
    local out = assert(GSA.codec.decode(file:read('*a')))
    file:close()
    return out
end
local inputs, expected = read('inputs'), read('expected')
assert(inputs.suite == 'hist-09-raw-to-office/0.1.0' and expected.suite == inputs.suite)
local boundary = GSA.serra_boundary_pair
local sites = boundary.reference_layout()
local site = sites[1]
assert(site.id == inputs.monument_id and #inputs.cases == 5 and #expected.cases == 5)
local frozen_layout = assert(GSA.codec.encode(sites))
local function near(a,b)
    if b == nil or b == GSA.codec.null then assert(a == nil); return end
    assert(type(a) == 'number' and math.abs(a-b) < 1e-6)
end
for index, test in ipairs(inputs.cases) do
    local desired = expected.cases[index]
    assert(desired.id == test.id)
    local raws = {}
    for i, value in ipairs(test.shots) do
        raws[i] = {monument_id = site.id}
        for k,v in pairs(value) do raws[i][k] = v end
    end
    local frozen_shots = assert(GSA.codec.encode(raws))
    local computed = boundary.review_raw(site, raws)
    near(computed.repeat_3d_m, desired.repeat_3d_m)
    near(computed.horizontal_offset_m, desired.horizontal_offset_m)
    if desired.mean_enu_m == nil or desired.mean_enu_m == GSA.codec.null then
        assert(computed.mean_enu_m == nil)
    else
        for axis = 1, 3 do near(computed.mean_enu_m[axis], desired.mean_enu_m[axis]) end
    end
    assert(computed.resolved == desired.resolved and computed.displaced == desired.displaced, test.id)
    assert(GSA.codec.encode(raws) == frozen_shots and GSA.codec.encode(sites) == frozen_layout)
end
print('GSA_MTA_SERRA_RAW_OFFICE_PASS 5')
