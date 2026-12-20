-- Exact original Night of Rain range corridor, used for a private teaching replay.
-- It establishes no MTA route, live sensor, eligibility, or Office submission.
local layout, beacon = GSA.rain_reference_layout, GSA.tunnel_pose
local R = {}
GSA.rain_range_replay = R
local AREA = 'waterfront_rain_avenue'

local function finite(value)
    return type(value)=='number' and value==value and math.abs(value)<math.huge
end

function R.observe(position,heading_rad,tick)
    if type(position)~='table' or not finite(position[1]) or not finite(position[2])
            or not finite(position[3]) or not finite(heading_rad) or not finite(tick)
            or tick<0 or tick>=2^43 or tick%1~=0 then return nil end
    local site=layout.read()
    local id=layout.station_at_east(site,position[1])
    local packet=beacon.observe_station(position,heading_rad,tick,id,layout.station_origin(site,id))
    packet.corridor=AREA
    return packet
end

function R.solve(packet,time_s)
    assert(type(packet)=='table' and packet.corridor==AREA and packet.zupt_portal==nil,
        'not a Waterfront rain range observation')
    assert(finite(time_s),'invalid Waterfront pose timestamp')
    local site=layout.read()
    local origin=assert(layout.station_origin(site,packet.station),'invalid Waterfront range station')
    local pose=beacon.solve_station(packet,time_s,origin)
    local at=pose.position_enu_m
    local west,east=site.centerline[1],site.centerline[2]
    -- Original recovered-position envelope, neither capturable lane nor Office crop.
    assert(at[1]>=west[1]-site.extension-.1 and at[1]<=east[1]+site.extension+.1
        and math.abs(at[2]-west[2])<=site.half_width+.1 and at[3]>=97.9 and at[3]<=103.1,
        'estimated position outside Waterfront range envelope')
    return pose
end

function R.reference_packet()
    -- One checked-in, source-pinned synthetic observation. No capture pose is stored.
    return {
        corridor=AREA, station=4,
        front={origin=2.946733892718014,east=4.003652745312299,north=4.978494147517445,up=5.007956277224195},
        rear={origin=3.0988466416730898,east=5.4278044153724485,north=4.566165031991687,up=5.09991928871969}
    },7.0
end
