-- Original HIST-11 range-only pose. No field capture or upload entry point.
GSA = GSA or {}
local R = {}
GSA.finale_sector_range = R
local Geometry, Pose = GSA.finale_sector_geometry, GSA.tunnel_pose
local STEP, LAST, LANE_ALLOWANCE = 8, 8, .05

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < math.huge
end

local function station_at(chainage)
    local x = chainage / STEP
    local whole = math.floor(x)
    local f = x - whole
    -- Original Math.Round: ties to even before endpoint clamping.
    if f > .5 or (f == .5 and whole % 2 ~= 0) then whole = whole + 1 end
    return math.max(0, math.min(LAST, whole))
end

local function origin(id, start, station)
    local e = start[1] + station * STEP
    return {e, start[2] + 3.8, Geometry.drive_up(id, e) + .4}
end

function R.observe(id, position, heading, tick)
    local anchors = Geometry.anchors(id)
    if not anchors or type(position) ~= 'table'
            or not finite(position[1]) or not finite(position[2]) or not finite(position[3])
            or not finite(heading) or not finite(tick) or tick % 1 ~= 0 or tick < 1 or tick >= 2^43 then
        return nil
    end
    local station = station_at(position[1]-anchors.start[1])
    local observed = Pose.observe_station(position, heading, tick, station, origin(id, anchors.start, station))
    observed.corridor = id
    return observed
end

function R.solve(observed, time_s)
    assert(type(observed) == 'table' and observed.zupt_portal == nil, 'invalid finale range or portal tag')
    local id, station = observed.corridor, observed.station
    local anchors = assert(Geometry.anchors(id), 'unknown finale corridor')
    assert(finite(time_s), 'invalid finale timestamp')
    assert(finite(station) and station % 1 == 0 and station >= 0 and station <= LAST, 'invalid finale station')
    local pose = Pose.solve_station(observed, time_s, origin(id, anchors.start, station))
    assert(Geometry.lane_at(pose.position_enu_m, LANE_ALLOWANCE) == id, 'inconsistent finale range geometry')
    return pose
end
