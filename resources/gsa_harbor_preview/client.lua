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

addEvent(c.dismiss,true)
addEventHandler(c.dismiss,resourceRoot,function(id)
    if source==resourceRoot and state and state.id==id then remove() end
end,false)
addEventHandler('onClientResourceStop',resourceRoot,remove)
