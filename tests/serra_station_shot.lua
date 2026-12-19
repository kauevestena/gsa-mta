local root, fixture = assert(arg[1]), assert(arg[2])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/serra_boundary_pair.lua')

local function read(name)
    local handle = assert(io.open(fixture .. '/' .. name, 'rb'))
    local raw = handle:read('*a')
    handle:close()
    return assert(GSA.codec.decode(raw))
end

local inputs, expected = read('inputs.json'), read('expected.json')
assert(inputs.suite == 'hist-09-station-shot/0.1.0' and expected.suite == inputs.suite)
local passed, rejected = 0, 0
for _, case in ipairs(inputs.cases) do
    local shot = {}
    for key, value in pairs(inputs.defaults) do shot[key] = value end
    for key, value in pairs(case.shot) do shot[key] = value end
    local actual = GSA.serra_boundary_pair.reduce_shot(inputs.site_id, inputs.station_ground_enu_m, shot)
    local reference = expected.point_enu_m[case.id]
    assert(reference ~= nil, 'missing expectation for ' .. case.id)
    if type(reference) == 'table' and #reference == 3 then
        assert(type(actual) == 'table' and #actual == 3, case.id)
        for axis = 1, 3 do assert(math.abs(actual[axis] - reference[axis]) <= 1e-6, case.id) end
        passed = passed + 1
    else
        assert(reference == GSA.codec.null and actual == nil, case.id)
        rejected = rejected + 1
    end
end
assert(passed == 6 and rejected == 8)
print('GSA_MTA_SERRA_STATION_SHOT_PASS 14')
