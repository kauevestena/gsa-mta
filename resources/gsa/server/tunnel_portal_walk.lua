-- Private, temporary orientation drill. A map-relative translation is not the
-- authored tunnel, a native LiDAR scan, a ZUPT, or an upload/campaign receipt.
local Pose = GSA.tunnel_pose
local sessions = {}
local usage = 'Use /gsatunnelwalk <start|align|guide|status|park|stop|recollect [west-gap|east-gap|repeat-west|clear]>. Start outdoors on clear ground.'
local function say(player,message)
    outputChatBox('[GSA Tunnel Walk] '..message,player,180,230,255)
end
local function stop_park(session)
    if session.park_timer and isTimer(session.park_timer) then killTimer(session.park_timer) end
    session.park_timer=nil
end
local function clear_recollection(session)
    for _,blip in ipairs(session.recollection_blips or {}) do
        if isElement(blip) then destroyElement(blip) end
    end
    session.recollection_blips={}
end
local function clear(player)
    local session=sessions[player]
    if not session then return end
    sessions[player]=nil
    stop_park(session)
    clear_recollection(session)
    for _,blip in ipairs(session.blips) do
        if isElement(blip) then destroyElement(blip) end
    end
end
local function place(player,session,layout)
    -- Original portal marks are orange; the blue station only teaches
    -- the separate offload location. It is never a stop or upload here.
    for _,marker in ipairs({{0,230,159,55},{layout.span_m,230,159,55},{layout.midpoint_offset_m,85,181,221}}) do
        local blip=createBlip(session.x+session.east_x*marker[1],session.y+session.east_y*marker[1],session.z,0,2,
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

local function course_offsets(session,x,y,z)
    local dx,dy=x-session.x,y-session.y
    return dx*session.east_x+dy*session.east_y,dy*session.east_x-dx*session.east_y,z-session.z
end

local function position_in_course(session,x,y,z)
    return Pose.portal_walk_position(course_offsets(session,x,y,z))
end

local function drive_guide(player,session)
    local vehicle=getPedOccupiedVehicle(player)
    if not isElement(vehicle) or getVehicleOccupant(vehicle,0)~=player
        or getElementInterior(vehicle)~=0 or getElementDimension(vehicle)~=session.dimension then
        return say(player,'Use guide from the driver seat on this practice course.')
    end
    local x,y,z=getElementPosition(vehicle)
    local vx,vy,vz=getElementVelocity(vehicle)
    if not finite(x) or not finite(y) or not finite(z)
        or not finite(vx) or not finite(vy) or not finite(vz) then
        return say(player,'Vehicle position or speed is unavailable.')
    end
    local along,cross,up=course_offsets(session,x,y,z)
    local forward=(vx*session.east_x+vy*session.east_y)*50
    local flat=math.sqrt(vx*vx+vy*vy)*50
    if not finite(along) or not finite(cross) or not finite(up) or not finite(forward) or not finite(flat) then
        return say(player,'Vehicle position or speed is unavailable.')
    end
    say(player,string.format('Practice course: %+.1f m from west, %+.1f m sideways (left positive), %+.1f m in height.',along,cross,up))
    return say(player,string.format('Ground speed %.2f m/s; signed along-course speed %+.2f m/s. Original driving cue: about 3 m/s; this is not survey evidence.',flat,forward))
end

local function aligned_axis(player,dimension)
    local vehicle=getPedOccupiedVehicle(player)
    if not isElement(vehicle) or getVehicleOccupant(vehicle,0)~=player
        or getElementInterior(vehicle)~=0 or getElementDimension(vehicle)~=dimension then return nil end
    -- MTA's matrix second row is the vehicle forward direction. Project it
    -- onto the map plane, so road grade never tilts or stretches the course.
    local matrix=getElementMatrix(vehicle,false)
    local row=type(matrix)=='table' and matrix[2]
    if type(row)~='table' or not finite(row[1]) or not finite(row[2]) then return nil end
    local length=math.sqrt(row[1]^2+row[2]^2)
    if not finite(length) or length<0.1 then return nil end
    return row[1]/length,row[2]/length
end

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
    local pos=position_in_course(session,x,y,z)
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

local function recollect(player,session,mode)
    if mode=='clear' then clear_recollection(session);return say(player,'Recollection practice marks cleared; portal layout kept.') end
    local Practice=GSA.tunnel_recollection_practice
    local report=Practice and Practice.example(mode)
    local offsets=report and Practice.marker_offsets(report,Pose.portal_walk_layout())
    if not offsets then return say(player,'Use recollect west-gap, east-gap, repeat-west, or clear.') end
    local fresh={}
    for _,section in ipairs(offsets) do
        local d=section.portal_center_m
        local blip=createBlip(session.x+session.east_x*d,session.y+session.east_y*d,session.z,0,2,
            190,120,230,255,0,290,player)
        if blip then fresh[#fresh+1]=blip end
        if not blip or not setElementDimension(blip,session.dimension) then
            for _,b in ipairs(fresh) do if isElement(b) then destroyElement(b) end end
            return say(player,'Recollection markers unavailable; previous practice marks kept.')
        end
    end
    clear_recollection(session)
    session.recollection_blips=fresh
    if #fresh==0 then
        return say(player,'Prepared example: no road gaps. West stop repeated; visit the existing east portal mark. No survey evidence.')
    end
    local spans={}
    for _,section in ipairs(offsets) do
        spans[#spans+1]=string.format('%d–%d m',section.road_start_m,section.road_end_m)
    end
    say(player,'Prepared road sections: '..table.concat(spans,', ')..' from west road edge; portal approach adds 24 m.')
    return say(player,'Private purple dots mark section centers only. Existing portals and offload kept; no live survey evidence.')
end

addCommandHandler('gsatunnelwalk',function(player,_,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mode,submode=...
    local argc=select('#',...)
    if mode=='recollect' then
        if argc~=2 then return say(player,usage) end
    elseif argc~=1 or mode~='start' and mode~='align' and mode~='guide' and mode~='status' and mode~='stop' and mode~='park' then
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
    if mode=='start' or mode=='align' then
        local ex,ey=1,0
        if mode=='align' then
            ex,ey=aligned_axis(player,dimension)
            if not ex then return say(player,'As the driver, point the vehicle along clear, level ground before using align.') end
            x,y,z=getElementPosition(getPedOccupiedVehicle(player))
            if not finite(x) or not finite(y) or not finite(z) then return say(player,'Position not available.') end
        end
        clear(player)
        local layout=Pose.portal_walk_layout()
        local session={x=x,y=y,z=z,east_x=ex,east_y=ey,dimension=dimension,blips={},rehearsed={}}
        sessions[player]=session
        local direction=mode=='align' and 'ahead along the starting vehicle heading' or 'along map +X'
        say(player,string.format('West anchored here; east %.0f m %s at the same height. This is practice, not a road route.',layout.span_m,direction))
        return say(player,place(player,session,layout) and
            'Private radar: orange portal stops, blue midpoint offload reference. Use status for distances. Nothing is uploaded.' or
            'Radar unavailable. Status still gives distances to both portals and the blue midpoint.')
    end
    local session=sessions[player]
    if not session or dimension~=session.dimension then
        clear(player)
        return say(player,'No walk-through here. Use /gsatunnelwalk start.')
    end
    if mode=='recollect' then return recollect(player,session,submode) end
    if mode=='park' then return rehearse_park(player,session) end
    if mode=='guide' then return drive_guide(player,session) end
    local result=position_in_course(session,x,y,z)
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
