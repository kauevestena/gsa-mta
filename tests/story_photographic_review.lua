-- Test-only Office composition from prepared protected captures; never loaded by the resource.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
local J = GSA.codec
local fraction = dofile(resource .. '/core/story_image_fraction.lua')
local coverage = dofile(resource .. '/core/story_photo_coverage.lua')

local function compose(snapshot, recipe)
    local ids, validity = {}, {}
    for id, capture in pairs(snapshot) do
        ids[#ids+1], validity[id] = id, capture.valid
    end
    -- The fraction kernel selects once. Coverage reads only those IDs from this same
    -- snapshot, not the fixture-wide capture table or an earlier review's result.
    local selected = fraction.evaluate({photo_ids = ids, validity_by_photo_id = validity}, recipe)
    assert(selected.valid_image_fraction ~= nil, 'expected nonempty protected fixture selection')
    local photos = {}
    for _, id in ipairs(selected.selected_photo_ids) do
        local capture = assert(snapshot[id], 'selected capture missing from the protected snapshot')
        local facades, cells = {}, {}
        for _, index in ipairs(capture.facades) do
            local facade = string.format('facade_%02d', index)
            facades[#facades+1] = facade
            for _, column in ipairs(capture.columns) do
                cells[#cells+1] = string.format('coverage/%s/%d/0', facade, column)
            end
        end
        photos[#photos+1] = {photo_id = id, photo_valid = capture.valid,
            observed_facade_ids = facades, projected_cell_ids = cells}
    end
    local support = coverage.evaluate(photos)
    return {
        selected_photo_ids = selected.selected_photo_ids,
        valid_photo_count = selected.valid_photo_count,
        valid_image_fraction = selected.valid_image_fraction,
        valid_image_fraction_passed = selected.fraction_passed,
        covered_cell_count = support.covered_cell_count,
        coverage_passed = support.coverage_passed,
        missing_facade_ids = support.missing_facade_ids,
        all_facades_passed = support.all_facades_passed
    }
end

local file = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(file:read('*a')))
assert(file:close())
assert(suite.suite == 'hist-01-photographic-review/0.1.0')
local before = J.encode(suite)
local snapshots, reviews = {}, {}
for name, ids in pairs(suite.protected) do
    local snapshot = {}
    for _, id in ipairs(ids) do
        assert(snapshot[id] == nil, 'duplicate protected fixture ID')
        snapshot[id] = assert(suite.photos[id], 'unknown protected fixture ID')
    end
    snapshots[name] = snapshot
end
local recipes = {keep = 'keep-all', ['prune-rejected'] = 'prune-rejected'}
for _, review in ipairs(suite.reviews) do
    assert(reviews[review.id] == nil, 'duplicate fixture review')
    local snapshot = assert(snapshots[review.source])
    local original = J.encode(snapshot)
    local result = compose(snapshot, assert(recipes[review.recipe]))
    assert(J.encode(snapshot) == original, 'Office review changed the protected fixture snapshot')
    result.source = review.source
    reviews[review.id] = result
end

-- Same selected IDs and validity do not make an earlier geometry result reusable.
-- This separate test-only snapshot leaves fixture B and its records untouched.
local alternate = {}
for id, capture in pairs(snapshots.B) do alternate[id] = capture end
alternate.p09 = {valid = true, facades = {19}, columns = {0}}
local after = compose(alternate, 'prune-rejected')
local prior = assert(reviews['recollection-prune'])
assert(J.encode(after.selected_photo_ids) == J.encode(prior.selected_photo_ids)
    and after.valid_image_fraction == prior.valid_image_fraction)
assert(after.covered_cell_count == 71 and not after.coverage_passed
    and #after.missing_facade_ids == 1 and after.missing_facade_ids[1] == 'facade_20')
assert(J.encode(suite) == before, 'Office review changed the source fixture')

local out = assert(io.open(output_path, 'wb'))
assert(out:write(J.encode({implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    input_sha256 = digest, reviews = reviews}), '\n'))
assert(out:close())
print('PASS HIST-01 photographic Office: same selected captures for fraction, coverage and IDs; no stale geometry reuse')
