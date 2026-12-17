local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/finale_sector_pavement_fit.lua')
local J, F = GSA.codec, GSA.finale_sector_pavement_fit

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local bytes = assert(f:read('*a'))
    assert(f:close())
    return J.decode(bytes)
end

local i, e = read(inputs), read(expected)
assert(i.suite == 'hist-11-sector-pavement-fit/0.1.0' and e.suite == i.suite)
assert(#i.cases == 9 and #i.cases == #e.results)
local before = J.encode(i)
local observations = 0
for k, case in ipairs(i.cases) do
    local target = e.results[k].observation
    assert(case.id == e.results[k].id)
    local actual = F.observe(case)
    if type(target) ~= 'table' or target.elevation_m == nil then
        assert(actual == nil, case.id)
    else
        assert(actual ~= nil, case.id)
        observations = observations+1
        for field, value in pairs(target) do
            if field == 'lidar_count' then
                assert(actual[field] == value, case.id .. ':' .. field)
            else
                local tolerance = field == 'simulated_iri_m_per_km' and 5e-7 or 5e-10
                assert(type(actual[field]) == 'number' and math.abs(actual[field]-value) <= tolerance, case.id .. ':' .. field)
            end
        end
        for field in pairs(actual) do assert(target[field] ~= nil, 'unexpected observation field: ' .. field) end
    end
end
assert(observations == 5 and J.encode(i) == before, 'fit changed prepared evidence')
assert(F.observe({extractor_explicit_gap=false, section_points_enu_m={}}) == nil)
print('GSA_MTA_FINALE_SECTOR_PAVEMENT_FIT_PASS nine stations')
