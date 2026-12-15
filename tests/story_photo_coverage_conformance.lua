-- Replay the original support fixture without entering the MTA story or training path.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
local J = GSA.codec
local F = dofile(resource .. '/core/story_photo_coverage.lua')

local function photo(id, valid, raw_facade, columns)
    local projected = {}
    for _, column in ipairs(columns) do
        projected[#projected+1] = string.format('coverage/%s/%d/0', raw_facade, column)
    end
    return {photo_id = id, photo_valid = valid, observed_facade_ids = {raw_facade}, projected_cell_ids = projected}
end

-- Adapter diagnostics and the one-cell 71/72 boundary do not require the fixture's expected output file.
local synthetic = {}
for i = 1, 18 do
    local id = string.format('facade_%02d', i)
    synthetic[i] = photo(id, true, id, {0,1,2,3})
end
synthetic[18].projected_cell_ids[4] = nil
local outside = F.evaluate(synthetic)
assert(outside.covered_cell_count == 71 and not outside.coverage_passed)
synthetic[18].projected_cell_ids[4] = 'coverage/facade_18/3/0'
assert(F.evaluate(synthetic).coverage_passed)
local malformed = {
    photo('duplicate', false, 'facade_01', {0}),
    photo('duplicate', true, 'facade_01', {0}),
    photo('unknown', true, 'facade_21', {0}),
    photo('known', true, 'facade_02', {0,0})
}
local qualified, diagnostics = F.evaluate(malformed)
assert(qualified.covered_cell_count == 1 and qualified.observed_facade_count == 1)
assert(diagnostics.duplicate_photos == 1 and diagnostics.invalid_photos == 1
    and diagnostics.unknown_facade_claims == 1 and diagnostics.unknown_cell_claims == 1)

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-01-image-coverage/0.1.0' and suite.mission == 'HIST-01'
    and suite.surface_id == 'commerce_facade_planes')
assert(F.matches_support(suite.required_facade_ids, suite.allowed_cell_ids, suite.cell_area_m2))

local probes = {}
for _, case in ipairs(suite.cases) do
    assert(probes[case.id] == nil, 'duplicate fixture case: ' .. case.id)
    local photos = {}
    for _, group_id in ipairs(case.photo_groups) do
        local group = assert(suite.photo_groups[group_id], 'unknown fixture photo group')
        for index = group.first_facade, group.last_facade do
            local facade = string.format('facade_%02d', index)
            photos[#photos+1] = photo(group_id .. '\0' .. facade, group.photo_valid, facade, group.projected_columns)
        end
    end
    local before = J.encode(photos)
    probes[case.id] = F.evaluate(photos)
    assert(J.encode(photos) == before, 'aggregation changed fixture photo evidence')
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
