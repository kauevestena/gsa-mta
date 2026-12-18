-- Original HIST-11 three-probe pavement observation. This stage returns an
-- unprotected record for a LiDAR slice; it never buffers or offloads it.
GSA = GSA or {}
local C = {}
GSA.finale_sector_camera = C
local Geometry, Range, Field = GSA.finale_sector_geometry, GSA.finale_sector_range, GSA.finale_sector_field
local interval, hz, height, half_baseline = 15, 60, .8, .52

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

-- The server ray adapter returns the first hit's ENU height and authored
-- sector ID for an identified authored road, or nil. It may not skip
-- nearer obstructions. The caller supplies same-tick ranges and actual
-- rain intensity (zero when dry), not values from the Office.
function C.observe(state, at, tick, ranges, lens_fraction, rain_intensity, first_hit)
    if not finite(tick) or tick < 1 or tick >= 2^43 or tick % interval ~= 0 then return nil end
    local sector = Field.collect_sector(state, at)
    if not sector or type(ranges) ~= 'table' or ranges.corridor ~= sector then return nil end
    assert(type(first_hit) == 'function' and finite(lens_fraction) and finite(rain_intensity)
        and lens_fraction >= 0 and lens_fraction <= 1 and rain_intensity >= 0 and rain_intensity <= 1,
        'invalid finale camera inputs')
    local time = tick / hz
    local pose = Range.solve(ranges, time).position_enu_m
    local start = Geometry.anchors(sector).start
    local from_up = at[3] + height
    local function depth(offset)
        local from = {at[1], at[2]+offset, from_up}
        local to = {from[1], from[2], from_up-2}
        local up, road = first_hit(from, to)
        if road == sector and finite(up) and up <= from_up and up >= from_up-2 then
            return from_up - up
        end
    end
    local left, center, right
    -- Match the query order even if a first ray is blocked.
    left = depth(-half_baseline)
    center = depth(0)
    right = depth(half_baseline)
    local middle = center or 0
    return {sample_id='final_camera_' .. string.format('%.0f',tick), timestamp_s=time,
        camera_slot_id='van_pavement_down', strip_index=0, chainage_m=pose[1]-start[1],
        transverse_offset_m=pose[2]-start[2], estimated_elevation_m=pose[3]+height-middle,
        rut_mm=math.max(0,1000*(middle-((left or 0)+(right or 0))/2)),
        lens_obstruction=math.min(1,lens_fraction+.15*rain_intensity),
        occluded=left == nil or center == nil or right == nil}
end
