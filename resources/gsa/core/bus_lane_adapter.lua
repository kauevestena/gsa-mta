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

local function valid_frame(frame)
    return type(frame)=='table' and point(frame.origin) and finite(frame.nx) and finite(frame.ny)
        and math.abs(frame.nx^2+frame.ny^2-1)<=1e-9
end

function A.to_reference(frame,world)
    if not valid_frame(frame) or not point(world) then return nil end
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


-- The radar location is the modeled lane centre opposite the sign, at
-- the practice origin's height. It is not an observation of a road.
function A.waypoint_world(frame,label)
    local target=GSA.bus_lane.reference_waypoint(label)
    if not target or not valid_frame(frame) then return nil end
    local e,n=target.centerline_east_m-E0,target.centerline_north_m-N0
    local world={frame.origin[1]+e*frame.ny+n*frame.nx,
        frame.origin[2]-e*frame.nx+n*frame.ny,frame.origin[3]}
    return point(world) and world or nil
end

-- Inverse transform for the six fictional sign centres themselves, as
-- opposed to the existing lane-centre practice waypoints.
function A.stop_world(frame,label)
    local target=GSA.bus_lane.reference_waypoint(label)
    if not target or not valid_frame(frame) then return nil end
    for _,stop in ipairs(GSA.bus_lane.reference_stops()) do
        if stop.id==target.id then
            local e,n,u=stop.center_enu_m[1]-E0,stop.center_enu_m[2]-N0,stop.center_enu_m[3]-U0
            local world={frame.origin[1]+e*frame.ny+n*frame.nx,
                frame.origin[2]-e*frame.nx+n*frame.ny,frame.origin[3]+u}
            return point(world) and world or nil
        end
    end
end
