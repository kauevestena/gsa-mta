-- Trusted server map declarations and private course-mount requests only.
-- Never accept an anchor, mount acknowledgement or survey evidence from a client.
local M={}
GSA.bus_course_host=M
local Adapter,Routes,Field=GSA.bus_lane_adapter,GSA.bus_route_declaration,GSA.bus_field_host
local layouts,dimensions,players={},{},{}
local function copy(p)return {p[1],p[2],p[3]} end
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function point(p)return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3]) end
function M.configure(dimension,corner,portEnd,waterfrontEnd)
    if not finite(dimension) or dimension%1~=0 or dimension<1 or dimension>65535
        or dimensions[dimension] or not point(corner) or not point(portEnd) or not point(waterfrontEnd) then return nil end
    local frame=Adapter.new(corner,{(portEnd[1]-corner[1])/230,(portEnd[2]-corner[2])/230,
        (portEnd[3]-corner[3])/230})
    if not frame then return nil end
    local d={id='port_waterfront_bus_corridor',dimension=dimension,interior=0,
        corner=copy(corner),port_end=copy(portEnd),waterfront_end=copy(waterfrontEnd),stops={}}
    for _,stop in ipairs(GSA.bus_lane.reference_stops()) do
        local region,ordinal=stop.id:match('^bus_stop_(%l+)_(%d%d)$')
        d.stops[stop.id]=Adapter.stop_world(frame,region..'-'..ordinal)
    end
    local route=Routes.declare(d)
    if not route then return nil end
    local handle={}
    local placement={dimension=dimension,corner=d.corner,port=d.port_end,waterfront=d.waterfront_end,route=route}
    layouts[handle],dimensions[dimension]=placement,placement
    return handle
end
function M.unconfigure(handle)
    local p=layouts[handle]
    if not p or p.session then return false end
    layouts[handle],dimensions[p.dimension]=nil,nil
    return true
end
local function release(p,s)
    if p.session~=s then return false end
    if s.field and not s.field.close() then return false end
    p.session=nil
    if players[s.player]==s then players[s.player]=nil end
    if s.requested and isElement(s.player) then
        triggerClientEvent(s.player,'gsa:busCourseUnmount',resourceRoot)
    end
    return true
end
local cancel
function M.open(player,handle,store,done)
    if type(done)~='function' then return false end
    local p=layouts[handle]
    if not p or p.session or players[player] or not isElement(player)
        or getElementType(player)~='player' or getElementDimension(player)~=p.dimension
        or getElementInterior(player)~=0 then done(nil,'invalid_private_course');return false end
    local assignment=GSA.bus_calendar_session.handle(player)
    if not assignment then done(nil,'invalid_assignment');return false end
    local s={player=player,vehicle=getPedOccupiedVehicle(player)}
    p.session,players[player]=s,s
    local finished=false
    local started=Field.open(player,assignment,store,function(lease,reason)
        if finished then return end
        finished=true
        if not lease then release(p,s);done(nil,reason);return end
        s.field=lease
        if s.cancelled or players[player]~=s or p.session~=s or not lease.sample() then
            release(p,s);done(nil,'field_host_changed');return
        end
        -- A successful dispatch means only that the owner was requested
        -- to mount visual assets. It is not proof of client geometry.
        s.requested=triggerClientEvent(player,'gsa:busCourseMount',resourceRoot,
            copy(p.corner),copy(p.port),copy(p.waterfront),p.dimension)==true
        if not s.requested then release(p,s);done(nil,'mount_dispatch_failed');return end
        done({sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.sample()
            if not current then cancel(player);return nil,why end
            current.mount_requested=true
            return current
        end,motion_sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.motion_sample()
            -- A transient invalid pose is not evidence and need not end
            -- an otherwise valid course. It cannot emit a mount or photo.
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,timed_motion_sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.timed_motion_sample()
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,virtual_truth_sample=function()
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.virtual_truth_sample()
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,modeled_navigation_sample=function(initial,provider)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            local current,why=lease.modeled_navigation_sample(initial,provider)
            if not current then return nil,why end
            current.mount_requested=true
            return current
        end,modeled_reference_sweep=function(tick,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_reference_sweep(tick,occluded,environment)
        end,modeled_reference_attempt=function(tick,resources,states,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_reference_attempt(tick,resources,states,occluded,environment)
        end,modeled_packet_preview=function(tick,resources,states,occluded,environment)
            if p.session~=s or players[player]~=s or s.cancelled then return nil,'field_host_changed' end
            return lease.modeled_packet_preview(tick,resources,states,occluded,environment)
        end,close=function()return release(p,s)end})
    end,p.route)
    if not started and not finished then finished=true;release(p,s);done(nil,'field_host_failed') end
    return started==true
end
cancel=function(player)
    local s=players[player]
    if not s then return end
    s.cancelled=true
    -- Geometry is never custody. Remove the private presentation even
    -- when a future nonempty field buffer prevents releasing its lease.
    if s.requested and isElement(player) then
        triggerClientEvent(player,'gsa:busCourseUnmount',resourceRoot)
        s.requested=false
    end
    if s.field then
        for _,p in pairs(layouts) do if p.session==s then release(p,s);break end end
    end
end
addEventHandler('onPlayerQuit',root,function()cancel(source)end)
addEventHandler('onPlayerLogout',root,function()cancel(source)end)
addEventHandler('onPlayerWasted',root,function()cancel(source)end)
addEventHandler('onPlayerVehicleExit',root,function(vehicle)
    local s=players[source]
    if s and s.vehicle==vehicle then cancel(source) end
end)
-- Native player or ride transitions invalidate even an in-flight mount
-- request. Unrelated element transitions must not affect the lease.
for _,event in ipairs({'onElementDimensionChange','onElementInteriorChange','onElementDestroy'}) do
    addEventHandler(event,root,function()
        if players[source] then cancel(source);return end
        for player,s in pairs(players) do
            if s.vehicle==source then cancel(player);break end
        end
    end)
end
addEventHandler('onResourceStop',resourceRoot,function()for player in pairs(players) do cancel(player) end end)
return M
