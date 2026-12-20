-- Bounded teaching evaluator on already-georeferenced protected inputs.
GSA = GSA or {}
local R = {}
GSA.rain_recipe = R

local radius_squared = 0.45*0.45 + 1e-12
-- 0.24f is 0x3e75c28f, or 16106127 / 2^26. The previous binary32 has an even
-- significand, so a binary64 input at their exact midpoint rounds down (and fails).
-- This threshold comparison is equivalent to rounding to binary32 first on [0,1].
local intensity_midpoint = (2*16106127-1) / 134217728
function R.bright_enough(intensity)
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

local function review(raw, recipe, inside, include_points)
    assert(#raw <= 256, 'exhaustive rain review is for small fixtures only')
    assert(recipe == 'filtered' or recipe == 'unfiltered', 'unknown rain recipe')
    local retained, retained_ids, derived_ids = {}, {}, {}
    for i, point in ipairs(raw) do
        if recipe == 'unfiltered' or (R.bright_enough(point.intensity) and has_support(raw, i)) then
            retained[#retained+1] = point
            retained_ids[#retained_ids+1] = point.id
        end
    end
    local recipe_removed = #raw - #retained
    local derived = include_points and {} or nil
    for _, point in ipairs(retained) do
        if inside(point.position_enu_m) then
            derived_ids[#derived_ids+1] = point.id
            if derived then derived[#derived+1] = point end
        end
    end
    return {recipe = recipe, input_count = #raw, removed_by_recipe = recipe_removed,
        retained_ids = retained_ids, derived_ids = derived_ids}, #retained - #derived_ids, derived
end

function R.review(raw, recipe, clip)
    return review(raw,recipe,function(p) return inside_clip(p,clip) end)
end

function R.review_original_office(raw, recipe, site, include_points)
    return review(raw,recipe,function(p) return GSA.rain_reference_layout.office_contains(site,p) end,include_points)
end
