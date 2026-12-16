local root = assert(arg[1])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/science.lua')
dofile(root .. '/core/tunnel_pose.lua')
local Pose = GSA.tunnel_pose

-- Construct independent test ranges directly from Euclidean distances.
local north = 7401820
local function measure(at, heading, station, portal, baseline, noise)
    local origin = {500660 + station*10, north+3.8, 99.975}
    local function ranges(side, salt)
        local de = at[1] + side * (baseline or 1.6) / 2 * math.cos(heading) - origin[1]
        local dn = at[2] + side * (baseline or 1.6) / 2 * math.sin(heading) - origin[2]
        local du = at[3] - origin[3]
        local function norm(x,y,z,i)
            return math.sqrt(x*x+y*y+z*z) + (noise and .0015 * math.sin(174.0*.37+(i+salt)*2.17) or 0)
        end
        return {origin = norm(de,dn,du,0), east = norm(de-4,dn,du,1),
            north = norm(de,dn+7.6,du,2), up = norm(de,dn,du-4,3)}
    end
    return {station=station, front=ranges(1,0), rear=ranges(-1,4), zupt_portal=portal}
end

local function close(a,b,tol) assert(math.abs(a-b) <= tol, string.format('expected %.8f, got %.8f',b,a)) end
local center = {500781.7,north-.6,100.55}
local yaw = -2.27
local record = measure(center,yaw,12)
record.estimated_position = {0,0,0} -- Neither a stored pose nor truth is a solve input.
local pose = Pose.solve(record,24)
for i=1,3 do close(pose.position_enu_m[i],center[i],1e-7) end
close(pose.heading_rad,yaw,1e-7)
assert(pose.time_s == 24 and pose.zupt_portal == nil)
local point = assert(GSA.science.transform({
    trajectory={pose}, estimated_time_offset_s=0, lever_arm_body_m={1,0,0},
    sensor_to_body_xyzw={0,0,0,1}, sensor_point_m={2,0,0}
}, 24))
close(point[1],center[1]+3*math.cos(yaw),1e-7)
close(point[2],center[2]+3*math.sin(yaw),1e-7)
close(point[3],center[3],1e-7)

local noisy = Pose.solve(measure(center,yaw,12,nil,nil,true),24)
for i=1,3 do close(noisy.position_enu_m[i],center[i],.015) end
close(noisy.heading_rad,yaw,.018)
local west, east = {500656,north,100}, {500904,north,100}
assert(Pose.solve(measure(west,0,0,0),0).zupt_portal == 0)
assert(Pose.solve(measure(east,math.pi,24,1),60).zupt_portal == 1)
assert(Pose.solve(measure(west,0,0),0).zupt_portal == nil)

local function rejected(x, time) assert(not pcall(Pose.solve,x,time or 0)) end
rejected(measure(west,0,0,1))
rejected(measure(east,0,24,0))
rejected(measure({west[1],north+2.2,100},0,0))
rejected(measure(center,0,12,nil,1.49))
rejected(measure(center,0,12,nil,1.71))
rejected(measure(east,0,25))
rejected(measure(west,0,.5))
rejected(measure(west,0,0,2))
for _, bad in ipairs({0,25,math.huge,0/0}) do
    local malformed = measure(west,0,0)
    malformed.front.up = bad
    rejected(malformed)
end
record.corridor = 'other'
rejected(record)
rejected(measure(west,0,0),math.huge)
print('PASS HIST-06 tunnel pose: recorded ranges, ENU/yaw, lever arm, original baseline and portal rejection')
