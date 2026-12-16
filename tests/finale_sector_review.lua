local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/finale_sector_review.lua')
local J, F = GSA.codec, GSA.finale_sector_review

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end

local suite = read(inputs)
assert(suite.suite == 'hist-11-sector-delivery/0.1.0' and #suite.cases == 7)
local actual = {}
for _, case in ipairs(suite.cases) do
    local before = J.encode(case)
    assert(actual[case.id] == nil)
    local result = F.review(case.protected_batches, case.quality)
    for i, id in ipairs(suite.sector_order) do assert(result.sectors[i].id == id) end
    actual[case.id] = {passed=result.passed, uploaded_ids=result.uploaded_ids, passed_ids=result.passed_ids}
    assert(J.encode(case) == before, 'review mutated protected evidence')
end
local truth = read(expected)
assert(truth.suite == suite.suite and J.encode(truth.reviews) == J.encode(actual))
assert(J.encode(actual['four-sectors-reviewed']) == J.encode(actual['reverse-upload-order-same-result']))
print('GSA_MTA_FINALE_SECTOR_REVIEW_PASS seven original Office scenarios')
