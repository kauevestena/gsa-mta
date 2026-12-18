-- Private, temporary orientation drill. A map-relative translation is not the
-- authored tunnel, a native LiDAR scan, a ZUPT, or an upload/campaign receipt.
local Pose = GSA.tunnel_pose
local sessions = {}
local usage = 'Use /gsatunnelwalk <start|status|stop>. Start outdoors on clear ground.'
local function say(player,message)
    outputChatBox('[GSA Tunnel Walk] '..message,player,180,230,255)
end
local function clear(player)
    local session=sessions[player]
    if not session then return end
    sessions[player]=nil
    for _,blip in ipairs(session.blips) do
        if isElement(blip) then destroyElement(blip) end
    end
end
local function place(player,session,span)
    for _,offset in ipairs({0,span}) do
        local blip=createBlip(session.x+offset,session.y,session.z,0,2,230,159,55,255,0,290,player)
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

addCommandHandler('gsatunnelwalk',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode=...
    if select('#',...)~=1 or mode~='start' and mode~='status' and mode~='stop' then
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
        local session={x=x,y=y,z=z,dimension=dimension,blips={}}
        sessions[player]=session
        say(player,string.format('West anchored here; east %.0f m along map +X at the same height. This is a practice translation, not a road route.',layout.span_m))
        return say(player,place(player,session,layout.span_m) and
            'Two orange radar marks are private. Use status near either mark; stay clear of obstacles.' or
            'Radar unavailable. Use status for distance; stay clear of obstacles.')
    end
    local session=sessions[player]
    if not session or dimension~=session.dimension then
        clear(player)
        return say(player,'No walk-through here. Use /gsatunnelwalk start.')
    end
    local result=Pose.portal_walk_position(x-session.x,y-session.y,z-session.z)
    if not result then return say(player,'Position not available.') end
    say(player,string.format('3D distance: west %.3f m, east %.3f m (rounded).',result.west_m,result.east_m))
    if result.portal==nil then return say(player,string.format('Outside both portal areas. Distance must be strictly under %.0f m in 3D.',Pose.portal_walk_layout().radius_m)) end
    return say(player,'Inside the '..(result.portal==0 and 'west' or 'east')..' portal area. Position only; no stop or survey was recorded.')
end)

for _,event in ipairs({'onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function() clear(source) end)
end
