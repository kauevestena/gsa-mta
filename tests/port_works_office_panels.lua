local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/port_works_review.lua')
local J, W = GSA.codec, GSA.port_works_review

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local value = J.decode(assert(file:read('*a')))
    assert(file:close())
    return value
end

local stimulus, truth = read(inputs), read(expected)
assert(stimulus.suite == 'hist-10-works-office-panels/0.1.0' and truth.suite == stimulus.suite)
local datum = 99.575
local centres = {{500270,7401360,.04},{500320,7401410,.08},{500270,7401460,.12},{500220,7401410,.06}}
local function samples(case)
    local out = {}
    for i, panel in ipairs(centres) do
        for epoch = 0, 4 do
            if not (i == 3 and epoch == 4 and case.omit_north_last) then
                local key = epoch
                if i == 3 and epoch == 4 and case.north_last_shares_key then key = 3 end
                out[#out+1] = {id=(i-1)*5+epoch, time_s=key*.01, number=1,
                    east=panel[1], north=panel[2], up=datum+panel[3]+case.residuals_m[i]}
            end
        end
    end
    return out
end

for _, case in ipairs(stimulus.cases) do
    local rows = samples(case)
    local before = J.encode(rows)
    local actual, want = assert(W.office_panels(rows)), assert(truth.cases[case.id])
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
for i, offset in ipairs({.25,-.25,.25,-.25,0}) do rows[i].up = rows[i].up+offset end
local result = assert(W.office_panels(rows))
assert(result.absolute == 'failed' and result.relative == 'passed' and result.relative_rmse_m < 1e-12)
local p = rows[1]
p.east, p.north, p.up = centres[1][1]+.8, centres[1][2]-.8, datum+.4
assert(W.office_panels(rows).plane_counts[1] == 5)
p.up = datum+.4+1e-9
assert(W.office_panels(rows).plane_counts[1] == 4)
p.up = math.huge
assert(W.office_panels(rows) == nil)
print('GSA_MTA_PORT_WORKS_OFFICE_PANELS_PASS absolute and relative sample populations')
