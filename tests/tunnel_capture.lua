local root = assert(arg[1])
dofile(root .. '/core/tunnel_pose.lua')
local Pose=GSA.tunnel_pose
local north,floor=7401820,99.575

local function near(a,b,eps)
    assert(math.abs(a-b)<eps, string.format('%.9f ~= %.9f',a,b))
end
local e,n,u,yaw,tick=500779.7,north-.6,100.55,-2.27,174
local data=Pose.capture({e,n,u},yaw,tick)
assert(data.station==12 and data.zupt_portal==nil and data.position==nil and data.heading_rad==nil)
-- Compute trusted expected values from explicit published anchors/antenna points.
local anchors={{500780,7401823.8,99.975},{500784,7401823.8,99.975},
    {500780,7401816.2,99.975},{500780,7401823.8,103.975}}
local keys={'origin','east','north','up'}
for _, sign in ipairs({1,-1}) do
    local a={e+.8*sign*math.cos(yaw),n+.8*sign*math.sin(yaw),u}
    local half=sign==1 and data.front or data.rear
    for i,b in ipairs(anchors) do
        local expected=math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2)
            + .0015*math.sin(tick*.37+(i-1+(sign==1 and 0 or 4))*2.17)
        near(half[keys[i]],expected,1e-8)
    end
end
local again=Pose.capture({e,n,u},yaw,tick)
local other_tick=Pose.capture({e,n,u},yaw,tick+1)
assert(data.front.origin==again.front.origin and data.front.origin~=other_tick.front.origin)
local estimated=Pose.solve(data,tick/60)
near(estimated.position_enu_m[1],e,.015)
near(estimated.position_enu_m[2],n,.015)
near(estimated.position_enu_m[3],u,.015)
near(estimated.heading_rad,yaw,.018)

local function station(east) return Pose.capture({east,north,100},0,99).station end
assert(station(500653)==0 and station(500907)==24)
assert(station(500665)==0 and station(500665.001)==1)
assert(station(500675)==2 and station(500685)==2 and station(500895)==24)

local function around(east, nav) return Pose.capture({east,north,100},0,120,nav) end
local fresh={estimate_time_s=2,last_zupt_time_s=1.95}
local stale={estimate_time_s=2,last_zupt_time_s=2-4/60}
local future={estimate_time_s=2,last_zupt_time_s=2.01}
assert(around(500656).zupt_portal==nil and around(500904).zupt_portal==nil)
assert(around(500656,stale).zupt_portal==nil and around(500904,future).zupt_portal==nil)
assert(around(500658,fresh).zupt_portal==nil and around(500906,fresh).zupt_portal==nil)
assert(around(500780,fresh).zupt_portal==nil)
assert(around(500656,{estimate_time_s=.061,last_zupt_time_s=0}).zupt_portal==0)
assert(around(500656,{estimate_time_s=.06101,last_zupt_time_s=0}).zupt_portal==nil)
assert(Pose.solve(around(500656,fresh),2).zupt_portal==0)
assert(Pose.solve(around(500904,fresh),2).zupt_portal==1)
assert(Pose.capture({500653,north+2,floor},0,tick))
assert(Pose.capture({500652.99,north,floor},0,tick)==nil)
assert(Pose.capture({500907.01,north,floor},0,tick)==nil)
assert(Pose.capture({500780,north+2.01,floor},0,tick)==nil)
assert(Pose.capture({500780,north,floor+3.01},0,tick)==nil)
assert(not pcall(Pose.capture,{e,n,u},0,0))
print('PASS HIST-06 capture ranges: both antennas, exact station ties, noise and original portal stop provenance')
