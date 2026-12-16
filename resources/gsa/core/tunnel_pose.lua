-- Original HIST-06 range-only horizontal pose and portal validation.
-- Uses the authored Port station geometry, not check plates or hidden truth.
GSA = GSA or {}
local Pose = {}
GSA.tunnel_pose = Pose

local WEST_PORTAL, EAST_PORTAL = 500656, 500904
local CENTER_NORTH, FLOOR_UP = 7401820, 99.575
local EAST_OFFSET, NORTH_OFFSET, UP_OFFSET = 4, -7.6, 4
local atan2 = math.atan2 or math.atan

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function valid_range(x)
    return finite(x) and x > 0 and x < 25
end

local function locate(ranges, origin)
    assert(type(ranges) == 'table' and valid_range(ranges.origin) and valid_range(ranges.east)
        and valid_range(ranges.north) and valid_range(ranges.up), 'invalid tunnel range')
    local base_sq = ranges.origin * ranges.origin
    local function component(observed, offset)
        return (base_sq - observed * observed + offset * offset) / (2 * offset)
    end
    return {origin[1] + component(ranges.east, EAST_OFFSET),
        origin[2] + component(ranges.north, NORTH_OFFSET),
        origin[3] + component(ranges.up, UP_OFFSET)}
end

function Pose.solve(observation, time_s)
    assert(type(observation) == 'table' and observation.corridor == nil, 'not a HIST-06 range observation')
    assert(finite(time_s), 'invalid pose timestamp')
    local station, portal = observation.station, observation.zupt_portal
    assert(finite(station) and station % 1 == 0 and station >= 0 and station <= 24
        and (portal == nil or portal == 0 or portal == 1), 'invalid tunnel station or portal')
    local origin = {WEST_PORTAL + 4 + station * 10, CENTER_NORTH + 3.8, FLOOR_UP + 0.4}
    local f, r = locate(observation.front, origin), locate(observation.rear, origin)
    local e, n, u = f[1]-r[1], f[2]-r[2], f[3]-r[3]
    local baseline = math.sqrt(e*e + n*n + u*u)
    assert(baseline >= 1.5 and baseline <= 1.7, 'inconsistent tunnel range baseline')
    local at = {(f[1]+r[1])/2, (f[2]+r[2])/2, (f[3]+r[3])/2}
    assert(math.abs(at[2] - CENTER_NORTH) <= 2.1, 'estimated position outside tunnel lane')

    -- A range solution may validate a recorded stationary update, never infer it.
    if portal ~= nil then
        local de = at[1] - (portal == 0 and WEST_PORTAL or EAST_PORTAL)
        local dn, du = at[2] - CENTER_NORTH, at[3] - 100
        assert(de*de + dn*dn + du*du < 2.05^2, 'recorded stop does not match estimated portal')
    end

    local yaw = atan2(n, e)
    return {time_s = time_s, position_enu_m = at,
        body_to_map_xyzw = {0, 0, math.sin(yaw/2), math.cos(yaw/2)},
        heading_rad = yaw, zupt_portal = portal}
end
