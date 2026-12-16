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

local suite = read(inputs)
assert(suite.suite == 'hist-10-works-delivery/0.1.0' and #suite.cases == 8)
local actual = {}
for _, case in ipairs(suite.cases) do
    local before = J.encode(case)
    assert(not actual[case.id])
    actual[case.id] = assert(W.review(case))
    assert(J.encode(case) == before, 'Office review mutated evidence')
end
local truth = read(expected)
assert(truth.suite == suite.suite and J.encode(actual) == J.encode(truth.reviews))

for _, mutate in ipairs({
    function(e) e.covered[3] = nil end,
    function(e) e.total[1] = 0 end,
    function(e) e.covered[2] = e.total[2] + 1 end,
    function(e) e.covered[2] = 90.5 end,
    function(e) e.covered[2] = 0 / 0 end,
    function(e) e.qualifying_field_uploads = -1 end,
    function(e) e.protected_batches = math.huge end,
    function(e) e.base_cloud_passed = 'yes' end
}) do
    local case = J.decode(J.encode(suite.cases[1]))
    mutate(case)
    local result, reason = W.review(case)
    assert(result == nil and reason == 'invalid_evidence')
end
print('GSA_MTA_PORT_WORKS_OFFICE_PASS eight original prepared Office cases')

local work_area = 'port_clandestine_perimeter'
local matching = {rack_calibrated = true, ranges_corridor = work_area}
local from_tunnel = {rack_calibrated = true, ranges_corridor = 'port_tunnel'}
local uncalibrated = {rack_calibrated = false, ranges_corridor = work_area}
local no_ranges = {rack_calibrated = true}
local raw = {
    {id = 'office', slices = {matching}},
    {id = 'tunnel', field_pad = 0, slices = {from_tunnel}},
    {id = 'unready', field_pad = 1, slices = {uncalibrated, no_ranges}},
    {id = 'mixed-zero', field_pad = 0, slices = {from_tunnel, matching, matching}},
    {id = 'second-pad', field_pad = 1, slices = {matching}},
}
local unchanged = J.encode(raw)
assert(W.field_upload_count({}) == 0)
assert(W.field_upload_count({raw[1], raw[2], raw[3]}) == 0)
assert(W.field_upload_count({raw[4]}) == 1)
assert(W.field_upload_count(raw) == 2)
assert(J.encode(raw) == unchanged)
for _, invalid in ipairs({
    {raw[1], raw[1]},
    {raw[1], {id = 'bad', field_pad = '0', slices = {matching}}},
    {raw[1], {id = 'bad', field_pad = 2, slices = {matching}}},
    {raw[1], {id = 'bad', field_pad = 0, slices = {{ranges_corridor = work_area}}}},
    {[1] = raw[1], [3] = raw[3]},
    {{id = 'bad', field_pad = 1, slices = {[1] = matching, [3] = matching}}},
}) do
    local result, reason = W.field_upload_count(invalid)
    assert(result == nil and reason == 'invalid_protected_batches')
end
local complete = {base_cloud_passed = true, covered = {100, 100, 100, 100},
    total = {100, 100, 100, 100}, eligible_points = 400,
    -- The bridge must never trust these prepared summaries.
    qualifying_field_uploads = 9, protected_batches = 9}
local office = assert(W.review_protected(complete, {raw[1]}))
assert(office.cloud_passed and office.format_valid and not office.field_upload_passed and not office.delivery_passed)
local field = assert(W.review_protected(complete, {raw[4]}))
assert(field.delivery_passed)
local empty = assert(W.review_protected(complete, {}))
assert(not empty.format_valid and not empty.delivery_passed)
assert(complete.qualifying_field_uploads == 9 and complete.protected_batches == 9)
print('GSA_MTA_PORT_WORKS_FIELD_EVIDENCE_PASS original field pad and calibrated worksite predicate')
