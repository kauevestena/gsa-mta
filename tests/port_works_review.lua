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
