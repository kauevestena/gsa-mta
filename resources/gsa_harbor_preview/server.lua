local c=HarborPreview
local sessions={}
local drivers={}
local serial=0
local function say(player,text)
    outputChatBox('[Harbor preview] '..text,player,220,195,125)
end
local function clear_vehicle(s,player)
    local vehicle=s.vehicle
    if not vehicle then return end
    s.vehicle=nil
    s.rehearsed=nil
    drivers[vehicle]=nil
    if not isElement(vehicle) then return end
    if isElement(player) and getPedOccupiedVehicle(player)==vehicle then removePedFromVehicle(player) end
    destroyElement(vehicle)
end

local function stage_vehicle(player,s)
    if not s or not s.ready or isPedDead(player) or isElementFrozen(player)
        or getElementDimension(player)~=s.dimension or getElementInterior(player)~=0 then
        return say(player,'Start the walk preview and wait for its collision check first.')
    end
    if s.vehicle and isElement(s.vehicle) then
        return say(player,'Your preview van is already available.')
    end
    local x,y,z=getElementPosition(player)
    if getPedOccupiedVehicle(player) or x < -12 or x > 0 or math.abs(y)>3 or math.abs(z-c.west_z)>2
        or (x-c.drive_x)^2+(y-c.drive_y)^2<2.5^2 then
        return say(player,'Stand clear on the west approach near where the preview began.')
    end
    clear_vehicle(s,player)
    local vehicle=createVehicle(c.drive_model,c.drive_x,c.drive_y,c.west_z+1.0,0,0,270)
    if not vehicle then return say(player,'Could not create the preview van.') end
    s.vehicle=vehicle
    drivers[vehicle]=player
    if not setElementDimension(vehicle,s.dimension) then
        clear_vehicle(s,player)
        return say(player,'Could not place the preview van in your private slot.')
    end
    say(player,'Enter the van as driver and follow the tunnel. No survey is recorded.')
end

local function stop_probe(s)
    if s.probe_timer and isTimer(s.probe_timer) then killTimer(s.probe_timer) end
    s.probe_timer=nil
end

local function close(player,mode)
    local s=sessions[player]
    if not s then return end
    sessions[player]=nil
    stop_probe(s)
    clear_vehicle(s,player)
    if s.timer and isTimer(s.timer) then killTimer(s.timer) end
    if mode=='quit' or not isElement(player) then return end
    triggerClientEvent(player,c.dismiss,resourceRoot,s.id)
    if s.frozen then setElementFrozen(player,false) end
    -- If a different resource has already taken the player to a new
    -- dimension or interior, leave its placement alone.
    if mode=='leave' or getElementInterior(player)~=0 then return end
    if getElementDimension(player)~=s.dimension then return end
    if not isPedDead(player) then
        setElementPosition(player,s.x,s.y,s.z)
        setElementRotation(player,s.rx,s.ry,s.rz)
    end
    setElementDimension(player,s.original_dimension)
end

local function free_dimension()
    local taken={}
    for _,s in pairs(sessions) do taken[s.dimension]=true end
    for _,kind in ipairs({'player','vehicle','object','ped'}) do
        for _,el in ipairs(getElementsByType(kind)) do
            taken[getElementDimension(el)]=true
        end
    end
    for d=c.first_dimension,c.last_dimension do
        if not taken[d] then return d end
    end
end

local function allowed_driver(vehicle,ped,seat)
    local owner=drivers[vehicle]
    local s=owner and sessions[owner]
    return s and s.vehicle==vehicle and s.ready and ped==owner and seat==0
        and getElementDimension(ped)==s.dimension and getElementInterior(ped)==0
        and getElementDimension(vehicle)==s.dimension and getElementInterior(vehicle)==0
end
local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end

local function current_driver_vehicle(player,s)
    local v=s and s.vehicle
    if not isElement(v) or isPedDead(player) or not allowed_driver(v,player,0)
        or getPedOccupiedVehicle(player)~=v or getVehicleOccupant(v,0)~=player then return nil end
    return v
end

-- Temporary diagnostic only: native contact flags and callback cadence
-- do not establish continuous survey evidence or an IMU stop.
local function ground_probe(player,s)
    local v=current_driver_vehicle(player,s)
    if not v then return say(player,'Use probe from the driver seat of your preview van.') end
    if s.probe_timer then return say(player,'A ground diagnostic or parking check is already running.') end
    local wrap=4294967296
    local last=getTickCount()%wrap
    local elapsed,count,touched,longest=0,0,0,0
    s.probe_timer=setTimer(function()
        if sessions[player]~=s then return end
        local now=getTickCount()%wrap
        local step=(now-last)%wrap
        last=now
        if step==0 or step>200 or current_driver_vehicle(player,s)~=v then
            stop_probe(s)
            if isElement(player) then say(player,'Ground diagnostic interrupted; no sample summary was recorded.') end
            return
        end
        elapsed=elapsed+step
        count=count+1
        if isVehicleOnGround(v)==true then touched=touched+1 end
        longest=math.max(longest,step)
        if elapsed>=2000 then
            stop_probe(s)
            say(player,string.format('Engine reported ground contact in %d/%d callbacks over %.2f s; largest sample gap %d ms.',
                touched,count,elapsed/1000,longest))
            say(player,'Diagnostic only. No continuous contact, survey stop, or scan was measured.')
            triggerClientEvent(player,c.deck_probe,resourceRoot,s.id,v)
        end
    end,50,0)
    if not s.probe_timer then return say(player,'Ground diagnostic could not start.') end
    return say(player,'Sampling engine ground contact for about 2 seconds; nothing will be saved.')
end

-- Rehearse both original orange stops on the private model. The body-center
-- and engine ground flag are practice cues only, never sensor/navigation proof.
local function parking_sample(player,s,v)
    if current_driver_vehicle(player,s)~=v or isVehicleOnGround(v)~=true then return nil end
    local x,y,z=getElementPosition(v)
    local vx,vy,vz=getElementVelocity(v)
    if not finite(x) or not finite(y) or not finite(z)
        or not finite(vx) or not finite(vy) or not finite(vz) then return nil end
    if (vx*vx+vy*vy+vz*vz)*50^2 >= 0.05^2 then return nil end
    local up=z-c.west_z
    for _,mark in ipairs({{c.west_x,'west'},{c.east_x,'east'}}) do
        if (x-mark[1])^2+y*y+up*up < 2^2 then return mark[2],x,y,z end
    end
end

local function rehearse_park(player,s)
    local v=current_driver_vehicle(player,s)
    if not v then return say(player,'Use park from the driver seat of your preview van.') end
    if s.probe_timer then return say(player,'A ground diagnostic or parking check is already running.') end
    local mark,x,y,z=parking_sample(player,s,v)
    if not mark then return say(player,'Stop on the deck within 2 m of an orange mark in 3D. Blue is not a stop.') end
    local wrap=4294967296
    local elapsed,last=0,getTickCount()%wrap
    s.probe_timer=setTimer(function()
        if sessions[player]~=s then return end
        local now=getTickCount()%wrap
        local step=(now-last)%wrap
        last=now
        local current,u,w,h=parking_sample(player,s,v)
        if step==0 or step>200 or current~=mark or (u-x)^2+(w-y)^2+(h-z)^2>0.10^2 then
            stop_probe(s)
            if isElement(player) then say(player,'Parking rehearsal interrupted. No stop was counted.') end
            return
        end
        elapsed=elapsed+step
        if elapsed>=2000 then
            stop_probe(s)
            s.rehearsed=s.rehearsed or {}
            s.rehearsed[mark]=true
            say(player,'Preview parking only: west '..(s.rehearsed.west and 'done' or 'pending')
                ..', east '..(s.rehearsed.east and 'done' or 'pending')
                ..'. No survey stop, scan or campaign credit.')
        end
    end,50,0)
    if not s.probe_timer then return say(player,'Parking check could not start.') end
    return say(player,'Stay still on the deck for 2 seconds. This is a parking rehearsal, not an instrument check.')
end

-- Instantaneous engine pose relative to the actual collision-checked course.
-- This is not a receiver fix, measured LiDAR range, or proof of a stop.
local function drive_guide(player,s)
    local v=current_driver_vehicle(player,s)
    if not v then return say(player,'Use guide from the driver seat of your preview van.') end
    local x,y,z=getElementPosition(v)
    local vx,vy,vz=getElementVelocity(v)
    if not finite(x) or not finite(y) or not finite(z)
        or not finite(vx) or not finite(vy) or not finite(vz) then
        return say(player,'Vehicle position or speed is unavailable.')
    end
    local speed=math.sqrt(vx*vx+vy*vy)*50
    local along=vx*50
    if not finite(speed) or not finite(along) then return say(player,'Vehicle speed is unavailable.') end
    say(player,string.format('Preview van: %+.1f m from west, %+.1f m sideways (left positive), %+.1f m in height.',
        x-c.west_x,y,z-c.west_z))
    say(player,string.format('Along the road: west %+.1f m | blue offload %+.1f m | east %+.1f m.',
        c.west_x-x,c.blue_x-x,c.east_x-x))
    return say(player,string.format('Ground speed %.2f m/s; eastward %+.2f m/s. About 3 m/s is a driving cue, not a survey rule.',
        speed,along))
end

addCommandHandler('gsaharborpreview',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or (mode~='start' and mode~='stop' and mode~='drive' and mode~='guide' and mode~='probe' and mode~='park') then
        return say(player,'Use /gsaharborpreview start, drive, guide, probe, park, or stop.')
    end
    if mode=='park' then return rehearse_park(player,sessions[player]) end
    if mode=='probe' then return ground_probe(player,sessions[player]) end
    if mode=='guide' then return drive_guide(player,sessions[player]) end
    if mode=='drive' then return stage_vehicle(player,sessions[player]) end
    if mode=='stop' then
        if not sessions[player] then return say(player,'No preview is active.') end
        close(player,'restore')
        return say(player,'Preview ended. No survey or campaign data was recorded.')
    end
    if sessions[player] then return say(player,'A preview is already active.') end
    if isPedDead(player) or getElementInterior(player)~=0 or getPedOccupiedVehicle(player)
        or isElementFrozen(player) then
        return say(player,'Begin on foot, outdoors, while your character can move.')
    end
    local d=free_dimension()
    if not d then return say(player,'No private preview slots are available.') end
    local x,y,z=getElementPosition(player)
    local rx,ry,rz=getElementRotation(player)
    serial=serial+1
    local s={id=serial,dimension=d,original_dimension=getElementDimension(player),
        x=x,y=y,z=z,rx=rx,ry=ry,rz=rz,changing=true}
    sessions[player]=s
    s.frozen=setElementFrozen(player,true)
    local placed=s.frozen and setElementDimension(player,d)
        and setElementPosition(player,c.stage_x,0,c.west_z+1.0)
        and setElementRotation(player,0,0,270)
    s.changing=false
    if not placed then
        close(player,'restore')
        return say(player,'Preview could not be placed.')
    end
    s.timer=setTimer(function()
        if sessions[player]~=s then return end
        close(player,'restore')
        say(player,'Tunnel collision was not ready in time. Returned to the original location.')
    end,12000,1)
    if not s.timer or not triggerClientEvent(player,c.mount,resourceRoot,s.id,d) then
        close(player,'restore')
        return say(player,'Preview could not be started.')
    end
    say(player,'Loading the private tunnel and checking its collision.')
end,true)

addEvent(c.report,true)
addEventHandler(c.report,resourceRoot,function(id,ready)
    if source~=resourceRoot or not client or type(ready)~='boolean' then return end
    local player=client
    local s=sessions[player]
    if not s or s.id~=id or s.ready or isPedDead(player)
        or getElementDimension(player)~=s.dimension or getElementInterior(player)~=0 then return end
    if not ready then
        close(player,'restore')
        return say(player,'Could not confirm the tunnel collision. Returned to the original location.')
    end
    if not setElementFrozen(player,false) then
        close(player,'restore')
        return say(player,'Could not release the preview character.')
    end
    s.ready=true
    s.frozen=false
    if s.timer and isTimer(s.timer) then killTimer(s.timer) end
    s.timer=nil
    say(player,'Walk east from the orange west stop, through the 200 m roof, to the orange east stop. Blue is the offload reference only.')
    say(player,'Use /gsaharborpreview drive on the west approach, or stop to return. No survey is recorded.')
end,false)

addEventHandler('onVehicleStartEnter',root,function(ped,seat)
    if drivers[source] and not allowed_driver(source,ped,seat) then cancelEvent() end
end)
addEventHandler('onVehicleEnter',root,function(ped,seat)
    if drivers[source] and not allowed_driver(source,ped,seat) then removePedFromVehicle(ped) end
end)
addEventHandler('onElementDestroy',root,function()
    local owner=drivers[source]
    local s=owner and sessions[owner]
    drivers[source]=nil
    if s and s.vehicle==source then
        stop_probe(s)
        s.vehicle=nil
        s.rehearsed=nil
    end
end)

addEventHandler('onPlayerQuit',root,function() close(source,'quit') end)
addEventHandler('onPlayerWasted',root,function() close(source,'restore') end)
for _,event in ipairs({'onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function()
        local s=sessions[source]
        if s and not s.changing then close(source,'leave') end
    end)
end
addEventHandler('onResourceStop',resourceRoot,function()
    local players={}
    for player in pairs(sessions) do players[#players+1]=player end
    for _,player in ipairs(players) do close(player,'restore') end
end)
