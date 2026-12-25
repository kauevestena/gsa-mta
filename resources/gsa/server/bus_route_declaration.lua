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
    local token={}
    registered[token]={frame=frame,dimension=d.dimension}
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
return M
