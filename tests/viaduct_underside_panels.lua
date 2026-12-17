local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/port_works_review.lua')
local J, V = GSA.codec, GSA.viaduct_underside_review

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local value = J.decode(assert(file:read('*a')))
    assert(file:close())
    return value
end

local stimulus, truth = read(inputs), read(expected)
assert(stimulus.suite == 'hist-07-underside-panels/0.1.0' and truth.suite == stimulus.suite)
assert(#stimulus.cases == 8)
local references = {{500650,7401200,105.52},{500680,7401200,105.48},{500710,7401200,105.44}}
local function samples(case)
    local out = {}
    for i, panel in ipairs(references) do
        for epoch = 0, 4 do
            local last_middle, last_east = i == 2 and epoch == 4, i == 3 and epoch == 4
            if not ((last_middle and case.drop_middle_last) or (last_east and case.drop_east_last)) then
                local id_slot = last_middle and case.repeat_middle_id and 3 or epoch
                local time_slot = last_middle and case.repeat_middle_time and 3 or epoch
                out[#out+1] = {id=(i-1)*5+id_slot, time_s=time_slot*.01, number=1,
                    east=panel[1], north=panel[2], up=panel[3]+case.residuals_m[i]}
            end
        end
    end
    return out
end

local function same_stream(rows)
    local stream = V.panel_accumulator()
    for _, point in ipairs(rows) do assert(stream.add(point)) end
    local actual = assert(stream.finish())
    assert(J.encode(actual) == J.encode(assert(V.office_panels(rows))))
    assert(stream.finish() == nil and stream.add(rows[1]) == nil)
    return actual
end

for _, case in ipairs(stimulus.cases) do
    local rows = samples(case)
    local before = J.encode(rows)
    local actual, want = same_stream(rows), assert(truth.cases[case.id])
    assert(J.encode(actual.plane_counts) == J.encode(want.plane_counts), case.id)
    assert(actual.absolute == want.absolute and actual.relative == want.relative, case.id)
    assert(actual.relative_pair_count == want.relative_pair_count, case.id)
    if type(want.relative_rmse_m) == 'number' then
        assert(math.abs(actual.relative_rmse_m - want.relative_rmse_m) < 1e-12, case.id)
    else
        assert(actual.relative_rmse_m == nil, case.id)
    end
    assert(before == J.encode(rows), case.id)
end

local rows = samples(stimulus.cases[1])
rows[1].east, rows[1].north, rows[1].up = 500650+.8,7401200-.8,105.6+.4
assert(same_stream(rows).plane_counts[1] == 5)
rows[1].up = 105.6+.4+1e-9
assert(same_stream(rows).plane_counts[1] == 4)
rows[1].up = math.huge
assert(V.office_panels(rows) == nil)
print('GSA_MTA_VIADUCT_UNDERSIDE_PANELS_PASS 8 prepared cases, no delivery')

-- An ID first seen between panels remains ineligible for absolute counts
-- but counts once in a relative population after crossing a panel boundary.
local test = samples(stimulus.cases[1])
local first = test[1]
table.insert(test, 1, {id=first.id, time_s=first.time_s, number=1,
    east=500665, north=first.north, up=first.up})
local witness = same_stream(test)
assert(witness.plane_counts[1] == 4 and witness.relative == 'passed')
same_stream({})
local broken = V.panel_accumulator()
assert(broken.add(test[1]) and broken.add({id=8}) == nil)
assert(broken.add(test[2]) == nil and broken.finish() == nil)
print('GSA_MTA_VIADUCT_PANEL_STREAM_PASS')
