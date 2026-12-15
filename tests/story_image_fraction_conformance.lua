-- Input-only replay of the original HIST-01 reviewed-image fraction.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
local J = GSA.codec
local F = dofile(resource .. '/core/story_image_fraction.lua')

-- A lookup may know about a pending record. Only the protected ID list selects it.
local not_protected = {photo_ids = {'rejected','rejected'}, validity_by_photo_id = {rejected = false, pending = true}}
local failed = F.evaluate(not_protected, 'prune-rejected')
assert(#failed.selected_photo_ids == 1 and failed.selected_photo_ids[1] == 'rejected'
    and failed.valid_image_fraction == 0 and failed.fraction_passed == false)
not_protected.photo_ids = {}
local absent = F.evaluate(not_protected, 'keep-all')
assert(absent.valid_image_fraction == nil and absent.fraction_passed == nil)

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-01-reviewed-images/0.1.0' and suite.mission == 'HIST-01')

local reviews, snapshots = {}, {}
local original = J.encode(suite)
for _, case in ipairs(suite.cases) do
    assert(reviews[case.id] == nil, 'duplicate reviewed-image case')
    local snapshot = {photo_ids = case.protected_photo_ids, validity_by_photo_id = {}}
    for _, id in ipairs(case.protected_photo_ids) do
        snapshot.validity_by_photo_id[id] = assert(suite.photos[id], 'unknown protected photo').valid
    end
    for _, id in ipairs(case.pending_photo_ids) do
        assert(suite.photos[id], 'unknown pending photo')
    end
    local before, results = J.encode(snapshot), {}
    for i, recipe in ipairs(case.recipes) do
        local result = F.evaluate(snapshot, recipe)
        if result.valid_image_fraction == nil then result.valid_image_fraction = J.null end
        if result.fraction_passed == nil then result.fraction_passed = J.null end
        results[i] = result
        assert(J.encode(snapshot) == before, 'review mutated the protected photo evidence')
    end
    reviews[case.id] = results
    snapshots[case.id] = {
        photo_ids = snapshot.photo_ids,
        validity_by_photo_id = next(snapshot.validity_by_photo_id) and snapshot.validity_by_photo_id or J.empty_object
    }
end
assert(J.encode(suite) == original, 'review mutated the input fixture')

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    input_sha256 = digest, reviews = reviews, protected_after = snapshots
}), '\n'))
assert(output:close())
