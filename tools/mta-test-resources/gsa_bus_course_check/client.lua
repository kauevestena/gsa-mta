-- Disposable client diagnostic, no native assignment or server evidence.
local owned
local stops={}
for _,region in ipairs({'port','waterfront'}) do
    for i=1,3 do
        local name=region..i
        stops[name]=string.format('bus_stop_%s_%02d',region,i)
    end
end
local function message(s)
    outputChatBox('[Bus Corridor check] '..s,225,216,170)
end
local function running()
    local resource=getResourceFromName('gsa_bus_course')
    return resource and getResourceState(resource)=='running'
end
local function release()
    local previous=owned
    owned=nil
    if previous and isElement(previous) and running() then
        exports.gsa_bus_course:unmountBusCourse(previous)
    end
end
local function command(_,action,extra)
    if action=='stop' and not extra then
        release()
        return message('Check stopped. No campaign or location changes.')
    end
    if not action or extra or (action~='mount' and action~='join' and action~='lane' and not stops[action]) then
        return message('Use mount, join, lane, port1, port2, port3, waterfront1, waterfront2, waterfront3 or stop.')
    end
    local p=BusCourseCheckPlacement
    if type(p)~='table' or type(p.dimension)~='number' or p.dimension%1~=0
        or p.dimension<1 or p.dimension>65535 then
        return message('An operator must configure a private test placement.')
    end
    if getElementDimension(localPlayer)~=p.dimension or getElementInterior(localPlayer)~=0 then
        return message('Join the configured private outdoor instance first.')
    end
    if not running() then return message('Start gsa_bus_course first.') end
    if owned and not isElement(owned) then owned=nil end
    if action=='mount' then
        if owned then return message('The test course is already mounted.') end
        local called,mounted,token=pcall(function()
            return exports.gsa_bus_course:mountBusCourseCheck(p.corner,p.portEnd,p.waterfrontEnd,p.dimension)
        end)
        if not called then return message('Identity-aware current gsa_bus_course kit required.') end
        if not mounted or not isElement(token) then
            return message('Cannot mount: '..tostring(token)..'.')
        end
        owned=token
        return message('Mounted locally. Walk to each stop before checking.')
    end
    if not owned then return message('Mount the course from this check console first.') end
    if action=='lane' then
        local called,row,reason=pcall(function()
            return exports.gsa_bus_course:inspectBusCourseLane(owned)
        end)
        if not called then return message('Current lane-aware gsa_bus_course kit required.') end
        if not row then return message('lane: '..tostring(reason)..'.') end
        local enu=row.reference_enu_m
        if row.source~='local_driver_position_not_capture' or type(row.in_lane)~='boolean'
            or type(enu)~='table' or type(enu[1])~='number' or type(enu[2])~='number' or type(enu[3])~='number' then
            return message('lane: invalid local result.')
        end
        return message(string.format('Local driver ENU %.3f / %.3f / %.3f m: %s painted lane. No capture or clock proof.',
            enu[1],enu[2],enu[3],row.in_lane and 'inside' or 'outside'))
    end
    if action=='join' then
        local called,rows,reason=pcall(function()
            return exports.gsa_bus_course:inspectBusCourseJoin(owned)
        end)
        if not called then return message('Current join-aware gsa_bus_course kit required.') end
        if not rows then return message('join: '..tostring(reason)..'.') end
        local parts={}
        for i,id in ipairs({'corner','port_side','join','waterfront_side'}) do
            local row=rows[i]
            if not row or row.id~=id or type(row.deck_up_m)~='number' then return message('join: invalid local result.') end
            parts[#parts+1]=string.format('%s %.3f m',id,row.deck_up_m)
        end
        return message('Deck residuals: '..table.concat(parts,', ')..'. Local collision only.')
    end
    local result,reason=exports.gsa_bus_course:inspectBusCourse(stops[action],owned)
    if not result then return message(action..': '..tostring(reason)..'.') end
    if result.stop_id~=stops[action] or type(result.deck_up_m)~='number'
        or type(result.stop_near_face_offset_m)~='number' then
        return message(action..': invalid local result.')
    end
    return message(string.format('%s: deck height error %.3f m; near stop face %.2f m. Local collision only.',
        action,result.deck_up_m,result.stop_near_face_offset_m))
end
addCommandHandler('gsabuscoursecheck',command)
addEventHandler('onClientElementDimensionChange',localPlayer,release)
addEventHandler('onClientElementInteriorChange',localPlayer,release)
addEventHandler('onClientResourceStop',resourceRoot,release)
