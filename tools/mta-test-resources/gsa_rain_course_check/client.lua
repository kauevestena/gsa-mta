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

local function command(_,action,extra)
    if action=='stop' and not extra then
        release()
        return message('Check stopped. No campaign or location changes.')
    end
    if not action or extra or (action~='mount' and not stations[action]) then
        return message('Use mount, west, middle, east, west_end, east_end or stop.')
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
