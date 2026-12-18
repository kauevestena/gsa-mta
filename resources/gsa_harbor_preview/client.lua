local c=HarborPreview
local state
local function remove()
    if not state then return end
    local old=state
    state=nil
    if old.timer and isTimer(old.timer) then killTimer(old.timer) end
    if old.object then exports.gsa_harbor_tunnel:unmountHarborTunnel() end
end

local function hits(object,ax,ay,az,bx,by,bz,expected)
    local found,x,y,z,element=processLineOfSight(ax,ay,az,bx,by,bz,false,false,false,true,false)
    if not found or element~=object then return false end
    if expected.z then return math.abs(z-expected.z)<0.05 end
    return math.abs(y-expected.y)<0.05
end

addEvent(c.mount,true)
addEventHandler(c.mount,resourceRoot,function(id,dimension)
    if source~=resourceRoot or type(id)~='number' or type(dimension)~='number' then return end
    remove()
    local s={id=id,dimension=dimension,tries=0}
    state=s
    s.timer=setTimer(function()
        if state~=s then return end
        s.tries=s.tries+1
        if getElementDimension(localPlayer)==dimension and getElementInterior(localPlayer)==0 then
            if not s.object then
                local obj=exports.gsa_harbor_tunnel:mountHarborTunnel(0,0,c.west_z,1,0,dimension)
                if obj then s.object=obj end
            end
            if s.object and isElement(s.object) and isElementStreamedIn(s.object) then
                local z=c.west_z
                local deck=hits(s.object,c.stage_x,0,z+2,c.stage_x,0,z-1,{z=z-0.425})
                local roof=hits(s.object,26,0,z+7,26,0,z+4.6,{z=z+5.60})
                local wall=hits(s.object,26,-6,z+1,26,0,z+1,{y=-5.3})
                if deck and roof and wall then
                    killTimer(s.timer)
                    s.timer=nil
                    s.ready=true
                    triggerServerEvent(c.report,resourceRoot,s.id,true)
                    return
                end
            end
        end
        if s.tries>=32 then
            remove()
            triggerServerEvent(c.report,resourceRoot,s.id,false)
        end
    end,250,0)
    if not s.timer then
        remove()
        triggerServerEvent(c.report,resourceRoot,id,false)
    end
end,false)

local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end

-- Local display only; never report the deck check or wheel flags to
-- the server as evidence. The ray checks the exact preview object.
addEvent(c.deck_probe,true)
addEventHandler(c.deck_probe,resourceRoot,function(id,vehicle)
    local s=state
    if source~=resourceRoot or not s or not s.ready or s.id~=id
        or not isElement(s.object) or not isElementStreamedIn(s.object)
        or not isElement(vehicle) or getPedOccupiedVehicle(localPlayer)~=vehicle
        or getVehicleOccupant(vehicle,0)~=localPlayer or getElementDimension(localPlayer)~=s.dimension
        or getElementDimension(vehicle)~=s.dimension or getElementInterior(localPlayer)~=0
        or getElementInterior(vehicle)~=0 then return end
    local x,y,z=getElementPosition(vehicle)
    if not finite(x) or not finite(y) or not finite(z) then return end
    local deck=hits(s.object,x,y,z+0.1,x,y,z-3.0,{z=c.west_z-0.425})
    local wheels='wheel contact API unavailable'
    if type(isVehicleWheelOnGround)=='function' then
        local count=0
        for i=0,3 do
            if isVehicleWheelOnGround(vehicle,i)==true then count=count+1 end
        end
        wheels=string.format('%d/4 wheels reporting contact',count)
    end
    outputChatBox('[Harbor preview] Local snapshot: '
        ..(deck and 'expected deck below van center' or 'expected deck not confirmed below van center')
        ..'; '..wheels..'. Diagnostic only.',220,195,125)
end,false)

addEvent(c.dismiss,true)
addEventHandler(c.dismiss,resourceRoot,function(id)
    if source==resourceRoot and state and state.id==id then remove() end
end,false)
addEventHandler('onClientResourceStop',resourceRoot,remove)
