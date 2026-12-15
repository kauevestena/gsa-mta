-- HIST-08 small-fixture reference replay only; never loaded by the MTA resource.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
local J = GSA.codec

local radius_squared = 0.45*0.45 + 1e-12
-- 0.24f is 0x3e75c28f, or 16106127 / 2^26. The previous binary32 has an even
-- significand, so a binary64 input at their exact midpoint rounds down (and fails).
-- This threshold comparison is equivalent to rounding to binary32 first on [0,1].
local intensity_midpoint = (2*16106127-1) / 134217728
local function bright_enough(intensity)
    assert(type(intensity) == 'number' and intensity >= 0 and intensity <= 1, 'invalid raw intensity')
    return intensity > intensity_midpoint
end

local function has_support(raw, i)
    local p, count = raw[i].position_enu_m, 0
    for j, other in ipairs(raw) do
        if i ~= j then
            local q = other.position_enu_m
            local dx, dy, dz = q[1]-p[1], q[2]-p[2], q[3]-p[3]
            if dx*dx + dy*dy + dz*dz <= radius_squared then
                count = count + 1
                if count == 2 then return true end
            end
        end
    end
    return false
end

local function inside_clip(p, clip)
    for axis = 1, 3 do
        if p[axis] < clip.min_enu_m[axis] or p[axis] > clip.max_enu_m[axis] then return false end
    end
    return true
end

local function review(raw, recipe, clip)
    assert(#raw <= 256, 'exhaustive rain replay is for small fixtures only')
    assert(recipe == 'filtered' or recipe == 'unfiltered', 'unknown rain recipe')
    local retained, retained_ids, derived_ids = {}, {}, {}
    for i, point in ipairs(raw) do
        if recipe == 'unfiltered' or (bright_enough(point.intensity) and has_support(raw, i)) then
            retained[#retained+1] = point
            retained_ids[#retained_ids+1] = point.id
        end
    end
    local recipe_removed = #raw - #retained
    for _, point in ipairs(retained) do
        if inside_clip(point.position_enu_m, clip) then derived_ids[#derived_ids+1] = point.id end
    end
    return {recipe = recipe, input_count = #raw, removed_by_recipe = recipe_removed,
        retained_ids = retained_ids, derived_ids = derived_ids}, #retained - #derived_ids
end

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
assert(not bright_enough(intensity_midpoint) and bright_enough(intensity_midpoint + 2^-55))
assert(bright_enough(16106127 / 67108864) and not bright_enough(16106126 / 67108864))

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
        local result, clipped = review(raw, recipe, suite.synthetic_clip)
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
