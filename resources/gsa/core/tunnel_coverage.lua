-- HIST-06 coverage checks preassigned distinct valid point counts over useful cells.
-- Cell clipping, point assignment and acquisition are fixture inputs, not this evaluator's job.
GSA = GSA or {}
local C = {}
GSA.tunnel_coverage = C

local coverage_minimum, density_minimum, roundoff = 0.90, 5.0, 1e-12

local function finite(value)
    return type(value) == 'number' and math.abs(value) < math.huge
end

local function nonnegative_integer(value)
    return finite(value) and value >= 0 and value % 1 == 0
end

local function array_size(values)
    assert(type(values) == 'table', 'expected a dense array')
    local count = 0
    for key in pairs(values) do
        assert(nonnegative_integer(key) and key >= 1, 'expected a dense array')
        count = count + 1
    end
    for index = 1, count do assert(values[index] ~= nil, 'expected a dense array') end
    return count
end

function C.evaluate(surface_id, cells, counts)
    assert(type(surface_id) == 'string' and #surface_id > 0, 'expected a surface ID')
    local n = array_size(cells)
    assert(n > 0 and array_size(counts) == n, 'expected one count per useful cell')
    local seen, gaps = {}, {}
    local area, points, covered = 0.0, 0.0, 0
    for i = 1, n do
        local cell, count = cells[i], counts[i]
        assert(type(cell) == 'table' and nonnegative_integer(cell.east_index)
            and nonnegative_integer(cell.north_index) and finite(cell.area_m2)
            and cell.area_m2 > 0, 'invalid useful cell')
        local center = cell.center_enu_m
        assert(array_size(center) == 3 and finite(center[1]) and finite(center[2])
            and finite(center[3]), 'invalid clipped cell center')
        assert(nonnegative_integer(count), 'invalid distinct valid point count')

        local id = string.format('%s:c_%d_%d', surface_id, cell.east_index, cell.north_index)
        assert(not seen[id], 'duplicate useful cell')
        seen[id] = true
        area, points = area + cell.area_m2, points + count
        if count > 0 and count / cell.area_m2 + roundoff >= density_minimum then
            covered = covered + 1
        else
            gaps[id] = {center_enu_m = {center[1], center[2], center[3]}}
        end
    end
    local fraction, density = covered / n, points / area
    return {
        coverage_fraction = fraction, coverage_passed = points > 0 and fraction + roundoff >= coverage_minimum,
        mean_density_pts_per_m2 = density, density_passed = points > 0 and density + roundoff >= density_minimum,
        recollection_areas = gaps
    }
end
