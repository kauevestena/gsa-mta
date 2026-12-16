local resource, input, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/serra_boundary_pair.lua')
local J, Boundary = GSA.codec, GSA.serra_boundary_pair
local function load_json(path)
    local file = assert(io.open(path, 'rb'))
    local body = assert(file:read('*a'))
    assert(file:close())
    return J.decode(body)
end

local cases = load_json(input)
assert(cases.suite == 'hist-09-boundary-pair/0.1.0')
local computed = {}
for _, case in ipairs(cases.cases) do
    assert(not computed[case.id])
    local source = J.encode(case)
    local result = Boundary.review(case.published_enu_m, case.occupations)
    local reversed = {}
    for i = #case.occupations, 1, -1 do reversed[#reversed+1] = case.occupations[i] end
    assert(J.encode(result) == J.encode(Boundary.review(case.published_enu_m, reversed)))
    assert(J.encode(case) == source, 'review edited the protected occupations or historic cadastre')
    computed[case.id] = result
end

-- Compare independent expectations only after both passes are complete.
local truth = load_json(expected)
assert(truth.suite == cases.suite and #cases.cases == 6)
local function scalar(actual, wanted)
    if wanted == J.null then assert(actual == nil)
    else assert(type(actual) == 'number' and math.abs(actual - wanted) < 1e-9) end
end
for id, want in pairs(truth.results) do
    local have = assert(computed[id])
    scalar(have.tick_a, want.station_ticks[1])
    scalar(have.tick_b, want.station_ticks[2])
    scalar(have.repeat_3d_m, want.repeat_3d_m)
    scalar(have.horizontal_offset_m, want.horizontal_offset_m)
    assert(have.resolved == want.resolved and have.displaced == want.displaced, id)
    if want.mean_enu_m == J.null then assert(have.mean_enu_m == nil)
    else
        assert(#have.mean_enu_m == 3)
        for i = 1, 3 do scalar(have.mean_enu_m[i], want.mean_enu_m[i]) end
    end
    computed[id] = nil
end
assert(next(computed) == nil)
print('GSA_MTA_SERRA_PRACTICE_REVIEW_PASS six historical pairs, both orders, unchanged source')
