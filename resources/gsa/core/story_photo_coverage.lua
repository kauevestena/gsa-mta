-- Original HIST-01 office evidence aggregation only. Not loaded by the MTA resource.
-- Inputs are already evaluated photos, not raw images, poses, or privacy decisions.
local F = {}
local required, required_set, allowed = {}, {}, {}
local cell_area_m2, cell_count, minimum = 4, 80, 0.90
for index = 1, 20 do
    local facade = string.format('facade_%02d', index)
    required[index], required_set[facade] = facade, true
    for column = 0, 3 do allowed[string.format('coverage/%s/%d/0', facade, column)] = true end
end

local function matches(array, mask, expected_count)
    if type(array) ~= 'table' or #array ~= expected_count then return false end
    local seen = {}
    for index = 1, expected_count do
        local id = array[index]
        if not mask[id] or seen[id] then return false end
        seen[id] = true
    end
    return true
end

function F.matches_support(required_ids, allowed_cells, area)
    return area == cell_area_m2 and matches(required_ids, required_set, #required)
        and matches(allowed_cells, allowed, cell_count)
end

function F.evaluate(photos)
    local seen, observed, covered = {}, {}, {}
    local covered_count = 0
    -- Diagnostics are adapter behavior, not additional original delivery rules.
    local diagnostics = {duplicate_photos = 0, invalid_photos = 0, unknown_facade_claims = 0, unknown_cell_claims = 0}
    for _, photo in ipairs(photos) do
        local id = photo.photo_id
        assert(type(id) == 'string' and #id > 0 and type(photo.photo_valid) == 'boolean', 'invalid photo envelope')
        if seen[id] then
            diagnostics.duplicate_photos = diagnostics.duplicate_photos + 1
        else
            seen[id] = true
            if photo.photo_valid then
                for _, facade in ipairs(photo.observed_facade_ids) do
                    if required_set[facade] then observed[facade] = true
                    else diagnostics.unknown_facade_claims = diagnostics.unknown_facade_claims + 1 end
                end
                for _, cell in ipairs(photo.projected_cell_ids) do
                    if not allowed[cell] then
                        diagnostics.unknown_cell_claims = diagnostics.unknown_cell_claims + 1
                    elseif not covered[cell] then
                        covered[cell], covered_count = true, covered_count + 1
                    end
                end
            else
                diagnostics.invalid_photos = diagnostics.invalid_photos + 1
            end
        end
    end
    local missing = {}
    for _, facade in ipairs(required) do
        if not observed[facade] then missing[#missing+1] = facade end
    end
    local fraction = covered_count / cell_count
    return {covered_cell_count = covered_count, covered_area_m2 = covered_count * cell_area_m2,
        coverage_fraction = fraction, coverage_passed = fraction + 1e-12 >= minimum,
        observed_facade_count = #required - #missing, missing_facade_ids = missing,
        all_facades_passed = #missing == 0}, diagnostics
end
return F
