local c=HarborPreview
local sessions={}
local serial=0
local function say(player,text)
    outputChatBox('[Harbor preview] '..text,player,220,195,125)
end
local function close(player,mode)
    local s=sessions[player]
    if not s then return end
    sessions[player]=nil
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

addCommandHandler('gsaharborpreview',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or (mode~='start' and mode~='stop') then
        return say(player,'Use /gsaharborpreview start or /gsaharborpreview stop.')
    end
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
    say(player,'Use /gsaharborpreview stop to return. This is a walk preview, not a survey mission.')
end,false)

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
