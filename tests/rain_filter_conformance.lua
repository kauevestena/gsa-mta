-- HIST-08 shared-fixture replay through the bounded resource teaching recipe.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
local J = GSA.codec

dofile(resource .. '/core/rain_recipe.lua')
local R = GSA.rain_recipe

local function select_view(upload, variant)
    if variant == 'as-listed' then return upload end
    local raw = {}
    assert(variant == 'reverse' or variant == 'invert-hidden-labels', 'unknown rain fixture variant')
    for i, p in ipairs(upload) do
        if variant == 'reverse' then
            raw[#upload-i+1] = p
        else
            raw[i] = {id = p.id, intensity = p.intensity, position_enu_m = p.position_enu_m,
                hidden_rain = not p.hidden_rain}
        end
    end
    return raw
end

-- Additional portable binary64 inputs exercise the exact round-to-even comparison boundary.
local intensity_midpoint = (2*16106127-1) / 134217728
assert(not R.bright_enough(intensity_midpoint) and R.bright_enough(intensity_midpoint + 2^-55))
assert(R.bright_enough(16106127 / 67108864) and not R.bright_enough(16106126 / 67108864))

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-08-rain-filter/0.1.0' and suite.mission == 'HIST-08')

local reviews, snapshots = {}, {}
local original = J.encode(suite.protected_uploads)
for _, case in ipairs(suite.cases) do
    assert(reviews[case.id] == nil, 'duplicate rain-filter case: ' .. case.id)
    local raw = select_view(assert(suite.protected_uploads[case.upload]), case.variant)
    local before, case_reviews = J.encode(raw), {}
    for i, recipe in ipairs(case.recipes) do
        local result, clipped = R.review(raw, recipe, suite.synthetic_clip)
        assert(result.input_count - result.removed_by_recipe - clipped == #result.derived_ids)
        assert(J.encode(raw) == before, 'a review modified the protected rain input')
        case_reviews[i] = result
    end
    snapshots[case.id], reviews[case.id] = raw, case_reviews
end
assert(J.encode(suite.protected_uploads) == original, 'a fixture variant modified an original upload')

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    input_sha256 = digest, reviews = reviews, protected_uploads_after = snapshots
}), '\n'))
assert(output:close())
