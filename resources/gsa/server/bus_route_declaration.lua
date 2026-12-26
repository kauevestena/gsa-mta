-- Trusted host declarations only. A registered frame is an immutable
-- placement of the original fictional geometry, not evidence that the
-- native roads or signs actually exist. No client event, command or capture.
local M={}
GSA.bus_route_declaration=M
local A,B=GSA.bus_lane_adapter,GSA.bus_lane
local registered=setmetatable({},{__mode='k'})
local tolerance=0.02 -- coordinate declaration roundoff; not a survey threshold
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function point(p)return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3]) end
local function dimension(n)return finite(n) and n%1==0 and n>=0 and n<=65535 end
function M.same_position(a,b)
    if not point(a) or not point(b) then return false end
    for i=1,3 do if math.abs(a[i]-b[i])>tolerance then return false end end
    return true
end

local function matches(frame,world,reference)
    local actual=A.to_reference(frame,world)
    return actual and math.abs(actual[1]-reference[1])<=tolerance
        and math.abs(actual[2]-reference[2])<=tolerance and math.abs(actual[3]-reference[3])<=tolerance
end
function M.declare(d)
    if type(d)~='table' or d.id~='port_waterfront_bus_corridor' or not dimension(d.dimension)
        or d.interior~=0 or not point(d.corner) or not point(d.port_end)
        or not point(d.waterfront_end) or type(d.stops)~='table' then return nil end
    local layout=B.reference_layout()
    local port,waterfront=layout.legs[1],layout.legs[2]
    local frame=A.new(d.corner,{(d.port_end[1]-d.corner[1])/230,
        (d.port_end[2]-d.corner[2])/230,(d.port_end[3]-d.corner[3])/230})
    if not frame or not matches(frame,d.corner,port.finish)
        or not matches(frame,d.port_end,port.start) or not matches(frame,d.waterfront_end,waterfront.finish) then return nil end
    local count=0
    for _ in pairs(d.stops) do count=count+1 end
    if count~=#layout.stop_signs then return nil end
    for _,stop in ipairs(layout.stop_signs) do
        if not point(d.stops[stop.id]) or not matches(frame,d.stops[stop.id],stop.center_enu_m) then return nil end
    end
    -- Optional trusted map declarations must place every original
    -- ordinary city upload anchor in this same rigid ENU frame. The
    -- course geometry alone cannot imply upload near a lane or stop.
    local upload_anchors
    if d.upload_anchors~=nil then
        if type(d.upload_anchors)~='table' or not GSA.bus_photo_offload then return nil end
        local original=GSA.bus_photo_offload.original_anchors()
        local count=0
        for _ in pairs(d.upload_anchors) do count=count+1 end
        if count~=#original then return nil end
        for _,row in ipairs(original) do
            if not point(d.upload_anchors[row.object_id])
                or not matches(frame,d.upload_anchors[row.object_id],row.position_enu) then return nil end
        end
        upload_anchors=original
    end
    local token={}
    registered[token]={frame=frame,dimension=d.dimension,upload_anchors=upload_anchors}
    return token
end
function M.matches_world(token,vehicle)
    local route=registered[token]
    return route~=nil and isElement(vehicle) and getElementType(vehicle)=='vehicle'
        and getElementInterior(vehicle)==0 and getElementDimension(vehicle)==route.dimension
end
function M.read(token,vehicle,calendar_s)
    if not M.matches_world(token,vehicle) or not finite(calendar_s) or calendar_s<0 then return nil end
    local route=registered[token]
    local world={getElementPosition(vehicle)}
    if not point(world) or not M.matches_world(token,vehicle) then return nil end
    local reference=A.to_reference(route.frame,world)
    if not reference then return nil end
    local passed,reason=B.capture_location(reference,calendar_s%86400)
    return {route_id='port_waterfront_bus_corridor',dimension=route.dimension,
        native_position_m=world,reference_enu_m=reference,in_lane=B.contains(reference),
        place_and_time_pass=passed,reason=reason}
end
-- Detached location read only, based on the original ENU centers,
-- not the declaration tolerance or supplied client coordinates.
-- A trusted declaration is not proof that native geometry streamed.
function M.upload_reference(token,reference)
    local route=registered[token]
    if not route or not route.upload_anchors then return nil,'upload_anchors_not_declared' end
    local near,why=GSA.bus_photo_offload.near(reference,route.upload_anchors)
    if near==nil then return nil,why end
    -- Every declared anchor matches an original eligible manifest object.
    -- Keep the unrounded horizontal distance and deterministic source-order
    -- tie resolution; the existing inclusive radius predicate is authority.
    local best,best_sq
    for _,anchor in ipairs(route.upload_anchors) do
        local e=reference[1]-anchor.position_enu[1]
        local n=reference[2]-anchor.position_enu[2]
        local squared=e*e+n*n
        if best_sq==nil or squared<best_sq then best,best_sq=anchor.object_id,squared end
    end
    if not best or not finite(best_sq) or near~=(best_sq<=100) then return nil,'invalid_upload_location' end
    return {near=near,nearest_anchor_id=best,horizontal_distance_m=math.sqrt(best_sq)}
end
function M.unload_location(token,vehicle)
    local route=registered[token]
    if not route or not route.upload_anchors then return nil,'upload_anchors_not_declared' end
    local location=M.read(token,vehicle,0)
    if not location then return nil,'invalid_route_sample' end
    local result,why=M.upload_reference(token,location.reference_enu_m)
    if not result then return nil,why end
    result.source='declared_original_upload_location_not_custody'
    result.reference_enu_m=location.reference_enu_m
    result.native_position_m=location.native_position_m
    return result
end
-- Native server ticks can cross the signed or unsigned 32-bit boundary.
-- A backwards/reset jump is not a physical elapsed interval.
local wrap,half=4294967296,2147483648
local function native_tick(n)
    if not finite(n) or n%1~=0 or n< -half or n>=wrap then return nil end
    return n%wrap
end
function M.native_tick_delta(first,last)
    local a,b=native_tick(first),native_tick(last)
    if a==nil or b==nil then return nil,'invalid_native_tick' end
    local delta=(b-a)%wrap
    if delta>=half then return nil,'native_tick_backward_or_reset' end
    return delta
end

-- Optional physical vehicle witness for the existing declared lane. This
-- remains native game truth, not a GNSS estimate, shutter or camera image.
-- Calendar seconds are never returned as a physical sensor timestamp.
function M.motion(token,vehicle,calendar_s)
    local location=M.read(token,vehicle,calendar_s)
    if not location then return nil,'invalid_route_sample' end
    local route=registered[token]
    local first=getTickCount()
    local matrix=getElementMatrix(vehicle,false)
    local velocity={getElementVelocity(vehicle)}
    local last=getTickCount()
    local span,clock_error=M.native_tick_delta(first,last)
    if span==nil then return nil,clock_error end
    if not M.matches_world(token,vehicle) then return nil,'field_route_changed' end
    local motion,why=GSA.bus_wagon_motion.read(route.frame,matrix,velocity,calendar_s%86400)
    if not motion then return nil,why end
    local final=M.read(token,vehicle,calendar_s)
    if not final then return nil,'field_route_changed' end
    if not M.same_position(motion.position_enu_m,location.reference_enu_m)
        or not M.same_position(final.native_position_m,location.native_position_m) then
        return nil,'native_pose_changed'
    end
    -- Declaration roundoff never expands the original inclusive lane
    -- or clock gate. Reject a sample straddling its exact boundary.
    local pass,reason=GSA.bus_lane.capture_location(motion.position_enu_m,calendar_s%86400)
    if GSA.bus_lane.contains(motion.position_enu_m)~=location.in_lane
        or pass~=location.place_and_time_pass or reason~=location.reason
        or final.in_lane~=location.in_lane or final.place_and_time_pass~=location.place_and_time_pass
        or final.reason~=location.reason then return nil,'native_pose_crosses_route_gate' end
    motion.time_s=nil
    return {route=location,physical_pose=motion,calendar_s=calendar_s,
        source='native_game_vehicle_truth_not_navigation_or_shutter',
        native_tick_window={begin_ms=native_tick(first),end_ms=native_tick(last),span_ms=span}}
end
return M
