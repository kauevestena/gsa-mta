local root = assert(arg[1])
for _,path in ipairs({'codec','science','tunnel_pose','tunnel_slice'}) do dofile(root..'/core/'..path..'.lua') end
local Slice = GSA.tunnel_slice
local function observation(east,north,up,yaw,station,portal)
    local function ranges(sign)
        local x=east+sign*.8*math.cos(yaw)-(500660+station*10)
        local y=north+sign*.8*math.sin(yaw)-7401823.8
        local z=up-99.975
        local function d(a,b,c) return math.sqrt(a*a+b*b+c*c) end
        return {origin=d(x,y,z),east=d(x-4,y,z),north=d(x,y+7.6,z),up=d(x,y,z-4)}
    end
    return {station=station,front=ranges(1),rear=ranges(-1),zupt_portal=portal}
end
local function fixture()
    local q = math.sqrt(.5)
    return {tick=120,time_s=2,profile_id='lidar-l5',rack_calibrated=true,
        stored_pose={position_enu_m={0,0,0}}, check_plate={0,0,0},
        tunnel_ranges=observation(500779,7401819.75,101,math.pi/2,12),
        mount={lever_arm_body_m={1,2,3},sensor_to_body_xyzw={q,0,0,q},time_offset_s=0},
        returns={{azimuth_rad=math.pi/2,elevation_rad=0,range_m=4,intensity=.4,number=1,total=2,rain=false},
            {azimuth_rad=0,elevation_rad=math.pi/2,range_m=3,intensity=.1,number=2,total=2,rain=true}}}
end
local function near(a,b) assert(math.abs(a-b)<1e-7, string.format('%s != %s',a,b)) end
local s = fixture()
local got = Slice.reconstruct(s)
local p1,p2 = got.samples[1],got.samples[2]
-- Mount roll +90 sends sensor +Y to body +Z and sensor +Z to body -Y.
-- Body heading +90 sends body +X north and body +Y west.
near(p1.east,500777); near(p1.north,7401820.75); near(p1.up,108)
near(p2.east,500780); near(p2.north,7401820.75); near(p2.up,104)
assert(p1.id==120*1024 and p2.id==p1.id+1 and p1.time_s==2 and p2.time_s==2)
assert(p1.intensity==.4 and p1.number==1 and not p1.rain and p2.intensity==.1 and p2.number==2 and p2.rain)
assert(got.zupt_portal==nil and got.rack_calibrated and got.tunnel_ranges and got.tick==120)
s.mount.lever_arm_body_m[1]=2
near(Slice.reconstruct(s).samples[1].north,7401821.75)
s.stored_pose, s.check_plate = nil, {1e20,-1e20,1e20}
near(Slice.reconstruct(s).samples[1].north,7401821.75)

local w=fixture()
w.tunnel_ranges=observation(500656,7401820,100,0,0,0)
assert(Slice.reconstruct(w).zupt_portal==0)
w.tunnel_ranges.zupt_portal=nil
assert(Slice.reconstruct(w).zupt_portal==nil)
w.tunnel_ranges.zupt_portal=1
assert(not pcall(Slice.reconstruct,w))
local function reject(mutate)
    local x=fixture()
    mutate(x)
    assert(not pcall(Slice.reconstruct,x))
end
reject(function(x) x.time_s=2.001 end)
reject(function(x) x.rack_calibrated=false end)
reject(function(x) x.mount.time_offset_s=.001 end)
reject(function(x) x.mount.sensor_to_body_xyzw={0,0,0,0} end)
reject(function(x) x.returns[1].range_m=0/0 end)
reject(function(x) x.returns[1].number=3 end)
reject(function(x) x.returns[1].total=4 end)
reject(function(x) x.returns[4]=x.returns[1] end)
reject(function(x) x.returns={} end)
local count=fixture()
for i=3,1024 do count.returns[i]=count.returns[1] end
assert(Slice.reconstruct(count).samples[1024].id == 121*1024-1)
count.tick,count.time_s=121,121/60
assert(Slice.reconstruct(count).samples[1].id == 121*1024)
count.returns[1025]=count.returns[1]
assert(not pcall(Slice.reconstruct,count))
print('PASS HIST-06 recorded slice: captured mount, measured returns, exact IDs and portal provenance')
