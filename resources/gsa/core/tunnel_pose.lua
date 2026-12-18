-- Original HIST-06 simulated capture and range-only Office positioning.
-- Only capture sees the vehicle pose. Solve never reads it or the check plates.
GSA = GSA or {}
local Pose = {}
GSA.tunnel_pose = Pose

local WEST_PORTAL, EAST_PORTAL = 500656, 500904
local CENTER_NORTH, FLOOR_UP = 7401820, 99.575
local EAST_OFFSET, NORTH_OFFSET, UP_OFFSET = 4, -7.6, 4
local STATION_STEP, LAST_STATION = 10, 24
local STATION_FIRST = WEST_PORTAL + 4
local ZUPT_MAX_AGE_S = 0.061
local PORTAL_RADIUS_M = 2
local atan2 = math.atan2 or math.atan

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function station_origin(station)
    return {STATION_FIRST + station * STATION_STEP, CENTER_NORTH + 3.8, FLOOR_UP + 0.4}
end

local function nearest_station(east)
    local x = (east - STATION_FIRST) / STATION_STEP
    local lower = math.floor(x)
    local fraction = x - lower
    -- C# Math.Round uses ties-to-even, including when traveling back west.
    if fraction > 0.5 or (fraction == 0.5 and lower % 2 ~= 0) then
        lower = lower + 1
    end
    return math.max(0, math.min(LAST_STATION, lower))
end

local function portal_at(e, n, u, radius)
    local dn, du = n - CENTER_NORTH, u - 100
    local function within(portal_e)
        local de = e - portal_e
        return de*de + dn*dn + du*du < radius^2
    end
    if within(WEST_PORTAL) then return 0 end
    if within(EAST_PORTAL) then return 1 end
    return nil
end

-- Position-only field orientation. This does not observe a range or a ZUPT.
function Pose.portal_walk_layout()
    local span=EAST_PORTAL-WEST_PORTAL
    return {span_m=span, midpoint_offset_m=span/2, radius_m=PORTAL_RADIUS_M}
end

function Pose.portal_walk_position(east, north, up)
    if not finite(east) or not finite(north) or not finite(up) then return nil end
    local span=EAST_PORTAL-WEST_PORTAL
    return {
        west_m=math.sqrt(east^2+north^2+up^2),
        east_m=math.sqrt((east-span)^2+north^2+up^2),
        blue_m=math.sqrt((east-span/2)^2+north^2+up^2),
        portal=portal_at(WEST_PORTAL+east,CENTER_NORTH+north,100+up,PORTAL_RADIUS_M),
    }
end

-- Capture-side frame for a future authored MTA tunnel. Supply the world
-- position of the original west portal reference (h=100 m), and the
-- horizontal world direction of original east. This is a rigid placement
-- in metre units, not calibration or an estimate from sensor observations.
-- No part of the Office decoder should call this with a truth pose.
function Pose.bind_authored_site(wx,wy,wz,east_x,east_y)
    if not finite(wx) or not finite(wy) or not finite(wz) or not finite(east_x) or not finite(east_y) then return nil end
    local norm=math.sqrt(east_x^2+east_y^2)
    if not finite(norm) or norm<1e-8 then return nil end
    local ex,ey=east_x/norm,east_y/norm
    return function(x,y,z,forward_x,forward_y)
        if not finite(x) or not finite(y) or not finite(z)
            or not finite(forward_x) or not finite(forward_y) then return nil end
        local dx,dy,dz=x-wx,y-wy,z-wz
        local forward_e,forward_n=forward_x*ex+forward_y*ey,forward_y*ex-forward_x*ey
        local strength=math.sqrt(forward_e^2+forward_n^2)
        local e,n,u=WEST_PORTAL+(dx*ex+dy*ey),CENTER_NORTH+(dy*ex-dx*ey),100+dz
        if not finite(e) or not finite(n) or not finite(u) or not finite(strength) or strength<1e-8 then return nil end
        return {e,n,u},atan2(forward_n,forward_e)
    end
end

-- Original car capture uses the terrain-following reference h=100 m
-- in Harbor Tunnel, not the 99.575 m mesh floor or a native van's body
-- center. Only an independently grounded sample may take this path.
-- The raw authored-site frame above still preserves an explicit height.
function Pose.bind_authored_ground_track(wx,wy,east_x,east_y)
    local transform=Pose.bind_authored_site(wx,wy,0,east_x,east_y)
    if not transform then return nil end
    return function(x,y,forward_x,forward_y,grounded)
        if grounded~=true then return nil end
        return transform(x,y,0,forward_x,forward_y)
    end
end

-- Adapted from CityPortTunnel.ObserveTunnelRanges and PortTunnelSurvey.Observe.
-- A caller may pass authoritative navigation timestamps; being near a mouth
-- alone cannot create a stop tag. This is not the physical stop detector.
function Pose.capture(position, heading_rad, tick, navigation)
    assert(type(position) == 'table' and finite(position[1]) and finite(position[2])
        and finite(position[3]) and finite(heading_rad) and finite(tick)
        and tick >= 1 and tick < 2^43 and tick % 1 == 0, 'invalid tunnel capture pose')
    local e, n, u = position[1], position[2], position[3]
    if e < WEST_PORTAL - 3 or e > EAST_PORTAL + 3 or math.abs(n - CENTER_NORTH) > 2
        or math.abs(u - FLOOR_UP) >= 3 then
        return nil
    end
    local portal
    if type(navigation) == 'table' and finite(navigation.estimate_time_s)
        and finite(navigation.last_zupt_time_s) then
        -- The capture adapter rejects a future timestamp as absent evidence.
        local age = navigation.estimate_time_s - navigation.last_zupt_time_s
        if age >= 0 and age <= ZUPT_MAX_AGE_S then portal = portal_at(e, n, u, PORTAL_RADIUS_M) end
    end
    local station = nearest_station(e)
    local origin = station_origin(station)
    local observed = Pose.observe_station(position, heading_rad, tick, station, origin)
    observed.zupt_portal = portal
    return observed
end

-- The original portal and worksite use the same orthogonal beacons. These
-- primitives do not select a station, corridor or stationary portal tag.
function Pose.observe_station(position, heading_rad, tick, station, origin)
    local e, n, u = position[1], position[2], position[3]
    local x, y = 0.8 * math.cos(heading_rad), 0.8 * math.sin(heading_rad)
    local function antenna(sign, salt)
        local de = e + sign*x - origin[1]
        local dn = n + sign*y - origin[2]
        local du = u - origin[3]
        local function range(a, b, c, i)
            return math.sqrt(a*a + b*b + c*c) + 0.0015 * math.sin(tick*0.37 + (salt+i)*2.17)
        end
        return {origin=range(de,dn,du,0), east=range(de-EAST_OFFSET,dn,du,1),
            north=range(de,dn-NORTH_OFFSET,du,2), up=range(de,dn,du-UP_OFFSET,3)}
    end
    return {station=station, front=antenna(1,0), rear=antenna(-1,4)}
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
    assert(finite(station) and station % 1 == 0 and station >= 0 and station <= LAST_STATION
        and (portal == nil or portal == 0 or portal == 1), 'invalid tunnel station or portal')
    local origin = station_origin(station)
    local solution = Pose.solve_station(observation, time_s, origin)
    local at = solution.position_enu_m
    assert(math.abs(at[2] - CENTER_NORTH) <= 2.1, 'estimated position outside tunnel lane')

    -- A range solution may validate a recorded stationary update, never infer it.
    if portal ~= nil then
        assert(portal_at(at[1], at[2], at[3], 2.05) == portal, 'recorded stop does not match estimated portal')
    end

    solution.zupt_portal = portal
    return solution
end

function Pose.solve_station(observation, time_s, origin)
    local f, r = locate(observation.front, origin), locate(observation.rear, origin)
    local e, n, u = f[1]-r[1], f[2]-r[2], f[3]-r[3]
    local baseline = math.sqrt(e*e + n*n + u*u)
    assert(baseline >= 1.5 and baseline <= 1.7, 'inconsistent tunnel range baseline')
    local at = {(f[1]+r[1])/2, (f[2]+r[2])/2, (f[3]+r[3])/2}
    local yaw = atan2(n, e)
    return {time_s = time_s, position_enu_m = at,
        body_to_map_xyzw = {0, 0, math.sin(yaw/2), math.cos(yaw/2)},
        heading_rad = yaw}
end
