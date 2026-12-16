local root=assert(arg[1])
for _,m in ipairs({'codec','science','navigation','tunnel_pose','tunnel_slice','tunnel_capture'}) do
    dofile(root..'/core/'..m..'.lua')
end
local C,N,Slice = GSA.tunnel_capture,GSA.navigation,GSA.tunnel_slice
local n, floor = 7401820,99.575
local function near(a,b,tol) assert(math.abs(a-b)<tol,string.format('%.9f != %.9f',a,b)) end

-- The original channel-major packet covers each ray once per revolution.
for _,item in ipairs({{'lidar-bench',6,1},{'lidar-l5',12,16},{'lidar-l6',12,32}}) do
    local seen,total={},0
    for tick=1,item[2] do
        local rays=C.sweep(item[1],tick)
        assert(#rays*3<=1024)
        local last_ch,last_az=-1,-1
        for _,ray in ipairs(rays) do
            assert(ray.channel>last_ch or (ray.channel==last_ch and ray.azimuth_index==last_az+1))
            local id=100*ray.channel+ray.azimuth_index
            assert(not seen[id])
            seen[id]=true
            total=total+1
            near(ray.direction_sensor[1]^2+ray.direction_sensor[2]^2+ray.direction_sensor[3]^2,1,1e-12)
            last_ch,last_az=ray.channel,ray.azimuth_index
        end
    end
    assert(total==item[3]*100)
end
local l4=C.sweep('lidar-bench',6)[1]
near(l4.azimuth_rad,-math.pi/2,1e-12); near(l4.elevation_rad,-.15,1e-12)
local l5=C.sweep('lidar-l5',12)[1]
near(l5.azimuth_rad,0,1e-12); near(l5.elevation_rad,-math.rad(15),1e-12)
assert(l5.direction_sensor[1]>.96 and l5.direction_sensor[2]==0)

local q=math.sqrt(.5)
local rack={calibrated=true,physical={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0},
    estimate={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}}
local nav=N.new('tactical')
local at={500779,n,100}
local calls=0
local slice=C.record(123,'lidar-bench',at,math.pi/2,rack,nav,true,
    function (src,dir,range,sigma,rain,ch,az,time)
        calls=calls+1
        assert(range==50 and sigma==.02 and not rain and ch==0 and time==123/60)
        assert(az>=50 and az<66)
        near(src[1],at[1],1e-10);near(src[2],n,1e-10);near(src[3],102,1e-10)
        -- Independent horizontal slab returns a measured slant range.
        local r=(floor-src[3])/dir[3]
        assert(r>0 and r<range)
        return {{range_m=r,intensity=.8,number=1,total=1,rain=false,world_hit={0,0,0}}}
    end)
assert(calls==16 and #slice.returns==16 and slice.tunnel_ranges.zupt_portal==nil)
assert(slice.world_pose==nil and slice.returns[1].world_hit==nil
    and slice.returns[1].east==nil and slice.returns[1].direction_sensor==nil)
rack.estimate.lever_arm_body_m[3]=7
assert(slice.mount.lever_arm_body_m[3]==2, 'captured mount must not follow future calibration')
local cloud=Slice.reconstruct(slice)
assert(#cloud.samples==16 and cloud.samples[1].id==123*1024)
for _,point in ipairs(cloud.samples) do near(point.up,floor,.015) end

local wet_calls=0
local empty=C.record(126,'lidar-bench',{500656,n,100},0,rack,nav,true,
    function(_,_,_,_,rain) assert(rain); wet_calls=wet_calls+1; return {} end)
assert(empty==nil and wet_calls==16,'original capture does not emit an empty LiDAR slice')
assert(C.record(126,'lidar-bench',{500651,n,100},0,nil,nav,true,
    function() error('outside lane did not reach sampler') end)==nil)
local function invalid_pulse(pulse)
    assert(not pcall(C.record,126,'lidar-bench',at,0,rack,nil,false,function() return pulse end))
end
invalid_pulse({{range_m=0,intensity=.8,number=1,total=1,rain=false}})
invalid_pulse({[2]={range_m=1,intensity=.8,number=1,total=1,rain=false}})
print('PASS HIST-06 pulse capture: full sweeps, measured ground, roof weather and copied mount')
