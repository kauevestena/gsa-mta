-- Original HIST-07 lane and recorded-range pose adapter.
GSA = GSA or {}
local V = {}
GSA.viaduct_field_range = V
local beacon = assert(GSA.tunnel_pose)
local AREA = 'port_viaduct'
local PAD_EASTING = {west=500620,east=500740}
local PAD_NORTHING, PAD_HEIGHT = 7401200, 100

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) < math.huge
end

function V.in_recording_lane(p)
    return type(p) == 'table' and finite(p[1]) and finite(p[2]) and finite(p[3])
        and p[1] >= 500620 and p[1] <= 500740 and math.abs(p[2]-7401200) <= 2 and p[3] > 98 and p[3] < 103
end

-- This is only local field eligibility. Neither a protected receipt
-- nor a tunnel stop follows from standing on a pad.
function V.field_pad_at(p)
    if type(p) ~= 'table' or not finite(p[1]) or not finite(p[2]) or not finite(p[3]) then return nil end
    local n, u = p[2]-PAD_NORTHING, p[3]-PAD_HEIGHT
    local cross_section = n*n + u*u
    local west, east = p[1]-PAD_EASTING.west, p[1]-PAD_EASTING.east
    if west*west + cross_section <= 64 then return 'west' end
    if east*east + cross_section <= 64 then return 'east' end
    return nil
end

-- The practice entry point takes local ENU offsets, not raw world positions.
function V.field_position_from_pad_offset(side, east, north, up)
    local easting = PAD_EASTING[side]
    if not easting or not finite(east) or not finite(north) or not finite(up) then return nil end
    return {easting+east,PAD_NORTHING+north,PAD_HEIGHT+up}
end

local function nearest(east)
    local x = (east - 500630)/10
    local floor = math.floor(x)
    local fraction = x-floor
    if fraction > .5 or (fraction == .5 and floor%2 ~= 0) then floor = floor+1 end
    return math.min(10, math.max(0, floor))
end

local function station_origin(station)
    return {500630+10*station,7401203.8,100}
end

-- Synthetic capture sees the vehicle pose; the result does not contain it.
function V.capture(position, heading_rad, tick)
    if not V.in_recording_lane(position) or not finite(heading_rad) or not finite(tick)
            or tick < 1 or tick >= 2^43 or tick%1 ~= 0 then return nil end
    local station = nearest(position[1])
    local record = beacon.observe_station(position, heading_rad, tick, station, station_origin(station))
    record.corridor = AREA
    return record
end

function V.solve(record, time_s)
    assert(type(record) == 'table' and record.corridor == AREA, 'not a viaduct range observation')
    assert(record.zupt_portal == nil, 'invalid viaduct portal')
    local station = record.station
    assert(finite(station) and station%1 == 0 and station >= 0 and station <= 10, 'invalid viaduct station')
    assert(finite(time_s), 'invalid pose timestamp')
    local result = beacon.solve_station(record, time_s, station_origin(station))
    local p = result.position_enu_m
    assert(p[1] >= 500620-.1 and p[1] <= 500740+.1 and math.abs(p[2]-7401200) <= 2.1
        and p[3] >= 97.9 and p[3] <= 103.1, 'estimated position outside viaduct lane')
    return result
end
