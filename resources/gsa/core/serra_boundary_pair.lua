-- Original HIST-09 per-mark calculation on already-reduced ENU occupations.
GSA = GSA or {}
local Boundary = {}
GSA.serra_boundary_pair = Boundary

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function point(value)
    return type(value) == 'table' and #value == 3
        and finite(value[1]) and finite(value[2]) and finite(value[3])
end

function Boundary.review(published, occupations)
    assert(point(published), 'invalid published ENU reference')
    local latest = {}
    for _, observation in ipairs(occupations) do
        local station, tick = observation.station, observation.tick
        assert((station == 'A' or station == 'B') and finite(tick) and tick > 0 and tick % 1 == 0
            and point(observation.point_enu_m), 'invalid boundary occupation')
        if not latest[station] or tick > latest[station].tick then latest[station] = observation end
    end

    local a, b = latest.A, latest.B
    local result = {tick_a = a and a.tick, tick_b = b and b.tick, resolved = false, displaced = false}
    if not a or not b then return result end

    local mean, repeat_squared, horizontal_squared = {}, 0, 0
    for axis = 1, 3 do
        local av, bv = a.point_enu_m[axis], b.point_enu_m[axis]
        mean[axis] = (av + bv) * 0.5
        repeat_squared = repeat_squared + (av - bv)^2
        if axis < 3 then horizontal_squared = horizontal_squared + (mean[axis] - published[axis])^2 end
    end

    result.mean_enu_m = mean
    result.repeat_3d_m = math.sqrt(repeat_squared)
    result.horizontal_offset_m = math.sqrt(horizontal_squared)
    result.resolved = result.repeat_3d_m <= 0.08
    result.displaced = result.resolved and result.horizontal_offset_m >= 1.5
    return result
end
