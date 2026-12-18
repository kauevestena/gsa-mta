-- Private, temporary orientation drill. A map-relative translation is not the
-- authored tunnel, a native LiDAR scan, a ZUPT, or an upload/campaign receipt.
local Pose = GSA.tunnel_pose
local sessions = {}
local usage = 'Use /gsatunnelwalk <start|status|park|stop>. Start outdoors on clear ground.'
local function say(player,message)
    outputChatBox('[GSA Tunnel Walk] '..message,player,180,230,255)
end
local function stop_park(session)
    if session.park_timer and isTimer(session.park_timer) then killTimer(session.park_timer) end
    session.park_timer=nil
end
local function clear(player)
    local session=sessions[player]
    if not session then return end
    sessions[player]=nil
    stop_park(session)
    for _,blip in ipairs(session.blips) do
        if isElement(blip) then destroyElement(blip) end
    end
end
local function place(player,session,layout)
    -- Original portal marks are orange; the blue station only teaches
    -- the separate offload location. It is never a stop or upload here.
    for _,marker in ipairs({{0,230,159,55},{layout.span_m,230,159,55},{layout.midpoint_offset_m,85,181,221}}) do
        local blip=createBlip(session.x+marker[1],session.y,session.z,0,2,
            marker[2],marker[3],marker[4],255,0,290,player)
        if blip then session.blips[#session.blips+1]=blip end
        if not blip or not setElementDimension(blip,session.dimension) then
            for _,placed in ipairs(session.blips) do
                if isElement(placed) then destroyElement(placed) end
            end
            session.blips={}
            return false
        end
    end
    return true
end
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end

-- Server position and velocity are a standstill rehearsal, not the
-- instrument's IMU, wheel measurement, or protected portal capture.
local function parked_sample(player, session, vehicle, initial)
    if not isElement(player) or isPedDead(player) or getElementInterior(player)~=0
        or getElementDimension(player)~=session.dimension or not isElement(vehicle)
        or getPedOccupiedVehicle(player)~=vehicle or getVehicleOccupant(vehicle,0)~=player
        or getElementInterior(vehicle)~=0 or getElementDimension(vehicle)~=session.dimension then
        return nil
    end
    local x,y,z=getElementPosition(vehicle)
    local vx,vy,vz=getElementVelocity(vehicle)
    if not finite(x) or not finite(y) or not finite(z)
        or not finite(vx) or not finite(vy) or not finite(vz)
        or math.sqrt(vx*vx+vy*vy+vz*vz)*50 >= 0.05 then return nil end
    local pos=Pose.portal_walk_position(x-session.x,y-session.y,z-session.z)
    if not pos or pos.portal==nil then return nil end
    if initial and (initial.portal~=pos.portal
        or (x-initial.x)^2+(y-initial.y)^2+(z-initial.z)^2 > 0.10^2) then return nil end
    return {portal=pos.portal,x=x,y=y,z=z}
end

local function rehearsal_status(session)
    local west,east=session.rehearsed[0],session.rehearsed[1]
    return 'Practice standstill (not survey evidence): west '..(west and 'done' or 'pending')
        ..', east '..(east and 'done' or 'pending')..'.'
end

local function rehearse_park(player,session)
    if session.park_timer then return say(player,'A park check is already running.') end
    local vehicle=getPedOccupiedVehicle(player)
    local first=parked_sample(player,session,vehicle)
    if not first then
        return say(player,'Park as the driver inside one portal in 3D, then try park again.')
    end
    local wrap=4294967296
    local elapsed,last=0,getTickCount()%wrap
    session.park_timer=setTimer(function()
        if sessions[player]~=session then return end
        local now=getTickCount()%wrap
        local step=(now-last)%wrap
        last=now
        if step==0 or step>200 or not parked_sample(player,session,vehicle,first) then
            stop_park(session)
            if isElement(player) then
                say(player,'Park check interrupted by motion, missing samples, or a vehicle change. Try again.')
            end
            return
        end
        elapsed=elapsed+step
        if elapsed>=2000 then
            stop_park(session)
            session.rehearsed[first.portal]=true
            say(player,'Held still for 2 seconds in practice. No instrument update, scan or campaign credit was recorded.')
            say(player,rehearsal_status(session))
        end
    end,50,0)
    if not session.park_timer then
        session.park_timer=nil
        return say(player,'Park check unavailable. Nothing was recorded.')
    end
    return say(player,'Hold still for 2 seconds. This checks practice movement only, not survey evidence.')
end

addCommandHandler('gsatunnelwalk',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or mode~='start' and mode~='status' and mode~='stop' and mode~='park' then
        return say(player,usage)
    end
    if mode=='stop' then
        clear(player)
        return say(player,'Walk-through ended. No survey or stop was recorded.')
    end
    if isPedDead(player) or getElementInterior(player)~=0 then
        clear(player)
        return say(player,'Spawn outdoors before using the tunnel walk-through.')
    end
    local dimension=getElementDimension(player)
    local x,y,z=getElementPosition(player)
    if not finite(dimension) or not finite(x) or not finite(y) or not finite(z) then
        return say(player,'Position not available.')
    end
    if mode=='start' then
        clear(player)
        local layout=Pose.portal_walk_layout()
        local session={x=x,y=y,z=z,dimension=dimension,blips={},rehearsed={}}
        sessions[player]=session
        say(player,string.format('West anchored here; east %.0f m along map +X at the same height. This is a practice translation, not a road route.',layout.span_m))
        return say(player,place(player,session,layout) and
            'Private radar: orange portal stops, blue midpoint offload reference. Use status for distances. Nothing is uploaded.' or
            'Radar unavailable. Status still gives distances to both portals and the blue midpoint.')
    end
    local session=sessions[player]
    if not session or dimension~=session.dimension then
        clear(player)
        return say(player,'No walk-through here. Use /gsatunnelwalk start.')
    end
    if mode=='park' then return rehearse_park(player,session) end
    local result=Pose.portal_walk_position(x-session.x,y-session.y,z-session.z)
    if not result then return say(player,'Position not available.') end
    say(player,string.format('3D distance (rounded): west %.3f m, east %.3f m, blue midpoint %.3f m.',
        result.west_m,result.east_m,result.blue_m))
    if result.portal==nil then
        say(player,string.format('Outside both portal areas. Distance must be strictly under %.0f m in 3D.',Pose.portal_walk_layout().radius_m))
    else
        say(player,'Inside the '..(result.portal==0 and 'west' or 'east')..' portal area. Position only; no stop or survey was recorded.')
    end
    return say(player,rehearsal_status(session))
end)

for _,event in ipairs({'onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function() clear(source) end)
end
