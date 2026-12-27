local owned
local stations={west=true,middle=true,east=true,west_end=true,east_end=true}

local function message(s)
    outputChatBox('[Night of Rain check] '..s,225,216,170)
end

local function isRunning()
    local resource=getResourceFromName('gsa_rain_course')
    return resource and getResourceState(resource)=='running'
end

local function release()
    local previous=owned
    owned=nil
    if previous and isElement(previous) and isRunning() then
        exports.gsa_rain_course:unmountRainCourse()
    end
end

local function command(_,action,extra,trailing)
    if action=='stop' and not extra and not trailing then
        release()
        return message('Check stopped. No campaign or location changes.')
    end
    if not action or trailing or (extra and action~='sample') or (action~='sample' and action~='mount' and action~='drive' and action~='station' and action~='solve' and not stations[action]) then
        return message('Use mount, drive, station, solve, sample <tick>, west, middle, east, west_end, east_end or stop.')
    end
    local p=RainCourseCheckPlacement
    if type(p)~='table' or type(p.dimension)~='number' or p.dimension%1~=0
            or p.dimension<1 or p.dimension>65535 then
        return message('An operator must configure a private test placement.')
    end
    if getElementDimension(localPlayer)~=p.dimension or getElementInterior(localPlayer)~=0 then
        return message('Join the configured private outdoor instance first.')
    end
    if not isRunning() then return message('Start gsa_rain_course first.') end
    if owned and not isElement(owned) then owned=nil end
    if action=='mount' then
        if owned then return message('The test course is already mounted.') end
        local object,reason=exports.gsa_rain_course:mountRainCourse(p.west,p.east,p.north,p.dimension)
        if not object then return message('Cannot mount: '..tostring(reason)..'.') end
        owned=object
        return message('Mounted locally. Walk to each station before checking.')
    end
    if not owned then return message('Mount the course from this check console first.') end
    if action=='sample' then
        local tick=type(extra)=='string' and extra:match('^%d+$') and tonumber(extra)
        if type(tick)~='number' or tick<0 or tick>=2^43 or tick%1~=0 then
            return message('sample: enter an integer teaching tick from 0 through 8796093022207.')
        end
        local called,row,reason=pcall(function()
            return exports.gsa_rain_course:inspectRainCourseSynthetic(owned,tick)
        end)
        if not called then return message('Current synthetic-range-aware gsa_rain_course kit required.') end
        if not row then return message('sample: '..tostring(reason)..'.') end
        local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
        if type(row)~='table' or row.source~='synthetic_local_range_practice_not_live_navigation'
            or row.teaching_tick~=tick or not finite(row.station) or row.station%1~=0 or row.station<0 or row.station>30
            or not finite(row.east_offset_m) or not finite(row.north_offset_m) or not finite(row.up_offset_m)
            or not finite(row.heading_rad) or math.abs(row.heading_rad)>math.pi
            or not finite(row.recovered_baseline_m) or row.recovered_baseline_m<1.5 or row.recovered_baseline_m>1.7 then
            return message('sample: invalid local result.')
        end
        return message(string.format('Synthetic tick %.0f, station %02d: local E %.3f N %.3f U %.3f m, heading %.2f deg, baseline %.3f m. Not a live navigation fix.',
            tick,row.station,row.east_offset_m,row.north_offset_m,row.up_offset_m,math.deg(row.heading_rad),row.recovered_baseline_m))
    end
    if action=='solve' then
        local called,row,reason=pcall(function()
            return exports.gsa_rain_course:inspectRainCourseRoundtrip(owned)
        end)
        if not called then return message('Current range-roundtrip-aware gsa_rain_course kit required.') end
        if not row then return message('solve: '..tostring(reason)..'.') end
        local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
        if type(row)~='table' or row.source~='ideal_local_range_roundtrip_not_navigation' or not finite(row.station)
            or row.station%1~=0 or row.station<0 or row.station>30
            or not finite(row.east_offset_m) or not finite(row.north_offset_m)
            or not finite(row.up_offset_m) or not finite(row.heading_rad)
            or not finite(row.recovered_baseline_m) or row.recovered_baseline_m<1.5 or row.recovered_baseline_m>1.7
            or math.abs(row.heading_rad)>math.pi then return message('solve: invalid local result.') end
        return message(string.format('Ideal station %02d range-only local E %.3f N %.3f U %.3f m, heading %.2f deg, baseline %.3f m. Not navigation or measured ranges.',
            row.station,row.east_offset_m,row.north_offset_m,row.up_offset_m,math.deg(row.heading_rad),row.recovered_baseline_m))
    end
    if action=='station' then
        local called,row,reason=pcall(function()
            return exports.gsa_rain_course:inspectRainCourseStation(owned)
        end)
        if not called then return message('Current station-check-aware gsa_rain_course kit required.') end
        if not row then return message('station: '..tostring(reason)..'.') end
        if row.source~='ideal_local_driver_geometry_not_observation' or type(row.station)~='number'
            or row.antenna_baseline_m~=1.6 then return message('station: invalid local result.') end
        for _,ranges in ipairs({row.front,row.rear}) do
            if type(ranges)~='table' or type(ranges.origin)~='number' or type(ranges.east)~='number'
                or type(ranges.north)~='number' or type(ranges.up)~='number' then
                return message('station: invalid local result.')
            end
        end
        if not row.front or not row.rear then return message('station: invalid local result.') end
        message(string.format('Ideal station %02d; antenna baseline 1.60 m. Local geometry, not measured ranges.',row.station))
        for _,entry in ipairs({{'Front',row.front},{'Rear',row.rear}}) do
            local r=entry[2]
            message(string.format('%s ranges O/E/N/U: %.3f / %.3f / %.3f / %.3f m.',entry[1],r.origin,r.east,r.north,r.up))
        end
        return
    end
    if action=='drive' then
        local called,row,reason=pcall(function()
            return exports.gsa_rain_course:inspectRainCourseDriver(owned)
        end)
        if not called then return message('Current driver-check-aware gsa_rain_course kit required.') end
        if not row then return message('drive: '..tostring(reason)..'.') end
        if row.source~='local_driver_surface_not_lidar' or type(row.east_offset_m)~='number'
            or type(row.north_offset_m)~='number' or type(row.surface_up_m)~='number'
            or type(row.expected_up_m)~='number' or type(row.up_error_m)~='number'
            or type(row.surface_id)~='string' or type(row.in_lane_at_top)~='boolean' then
            return message('drive: invalid local result.')
        end
        return message(string.format('%s E %.3f N %.3f: measured %.3f m; reference %.3f m; error %.3f m; %s survey lane at surface. No LiDAR or clock proof.',
            row.surface_id,row.east_offset_m,row.north_offset_m,row.surface_up_m,row.expected_up_m,row.up_error_m,row.in_lane_at_top and 'inside' or 'outside'))
    end
    local result,reason=exports.gsa_rain_course:inspectRainCourse(action)
    if not result then return message(action..': '..tostring(reason)..'.') end
    if result.verified_outside_end then
        return message(string.format('%s: deck %.3f m; outside end clear.',action,result.surface_up_m))
    end
    return message(string.format('%s: panel %.3f m; adjacent deck %.3f m.',
        action,result.surface_up_m,result.adjacent_deck_up_m))
end

addCommandHandler('gsaraincoursecheck',command)
addEventHandler('onClientElementDimensionChange',localPlayer,release)
addEventHandler('onClientElementInteriorChange',localPlayer,release)
addEventHandler('onClientResourceStop',resourceRoot,release)
