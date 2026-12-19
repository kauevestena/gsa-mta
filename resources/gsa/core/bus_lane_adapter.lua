-- One-to-one local metre frame for a modeled HIST-05 layout. This does
-- not declare the MTA map a georeferenced copy of São Datum.
local A={}
GSA.bus_lane_adapter=A
local E0,N0,U0=500900,7400900,100

local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end
local function point(p)
    return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3])
end

function A.new(origin,forward)
    if not point(origin) or not point(forward) then return nil end
    local length=math.sqrt(forward[1]^2+forward[2]^2)
    if length<0.5 or length>1.01 or math.abs(forward[3])>0.20 then return nil end
    return {origin={origin[1],origin[2],origin[3]},nx=forward[1]/length,ny=forward[2]/length}
end

function A.to_reference(frame,world)
    if type(frame)~='table' or not point(frame.origin) or not point(world)
        or not finite(frame.nx) or not finite(frame.ny)
        or math.abs(frame.nx^2+frame.ny^2-1)>1e-9 then return nil end
    local x,y=world[1]-frame.origin[1],world[2]-frame.origin[2]
    local e,n=x*frame.ny-y*frame.nx,x*frame.nx+y*frame.ny
    local u=world[3]-frame.origin[3]
    if not finite(e) or not finite(n) or not finite(u) then return nil end
    return {E0+e,N0+n,U0+u}, e, n
end

function A.read(frame,world,hour,minute)
    if not finite(hour) or not finite(minute) or hour<0 or hour>=24 or minute<0 or minute>=60
        or hour%1~=0 or minute%1~=0 then return nil end
    local ref,e,n=A.to_reference(frame,world)
    if not ref then return nil end
    local time=3600*hour+60*minute
    local qualified,reason=GSA.bus_lane.capture_location(ref,time)
    return {east_m=e,north_m=n,in_lane=GSA.bus_lane.contains(ref),window_open=GSA.bus_lane.is_open(time),
        location_and_time_pass=qualified,reason=reason}
end

-- Horizontal offsets relative to the declared starting frame, not GPS,
-- turn-by-turn routing, or a world-space San Andreas checkpoint.
function A.waypoint_offset(frame,world,label)
    local target=GSA.bus_lane.reference_waypoint(label)
    if not target then return nil,'unknown_bus_stop' end
    local ref=A.to_reference(frame,world)
    if not ref then return nil,'invalid_route_sample' end
    return {id=target.id,east_m=target.centerline_east_m-ref[1],north_m=target.centerline_north_m-ref[2]}
end
