-- Original worksite range evidence: capture may see the input pose; the
-- estimator reads only recorded ranges and the published station position.
GSA = GSA or {}
local R = {}
GSA.port_works_range = R
local geometry, beacon = GSA.port_works_geometry, GSA.tunnel_pose
local AREA = 'port_clandestine_perimeter'

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

function R.observe(position, heading_rad, capture_tick)
    local station = geometry.nearest_station(position)
    if station == nil or not finite(heading_rad) or not finite(capture_tick)
            or capture_tick < 1 or capture_tick >= 2^43 or capture_tick % 1 ~= 0 then return nil end
    local observed = beacon.observe_station(position, heading_rad, capture_tick, station,
        geometry.station(station))
    observed.corridor = AREA
    return observed
end

function R.solve(observed, time_s)
    assert(type(observed) == 'table' and observed.corridor == AREA and observed.zupt_portal == nil,
        'not a Ghost Construction range observation')
    assert(finite(time_s), 'invalid pose timestamp')
    local origin = assert(geometry.station(observed.station), 'invalid Ghost Construction range station')
    local pose = beacon.solve_station(observed, time_s, origin)
    assert(geometry.is_survey_lane(pose.position_enu_m, 0.1), 'estimated position outside worksite lane')
    return pose
end
