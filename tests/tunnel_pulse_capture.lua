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

-- An isolated native placement may rotate the whole corridor, but only
-- measured ranges and sampled pulses may enter the unmodified packet.
rack.estimate.lever_arm_body_m[3]=2
local world_a=assert(GSA.tunnel_pose.bind_authored_site(40,-5,20,1,0))
local world_b=assert(GSA.tunnel_pose.bind_authored_site(-130,40,200,.6,.8))
local function sampler(src,dir,range,sigma,rain)
    assert(not rain and sigma==.02)
    local distance=(floor-src[3])/dir[3]
    assert(distance>0 and distance<range)
    return {{range_m=distance,intensity=.8,number=1,total=1,rain=false,world_hit={1,2,3}}}
end
local ar=assert(C.record_at_site(world_a,123,'lidar-bench',163,-5,20,0,1,rack,nav,true,sampler))
local br=assert(C.record_at_site(world_b,123,'lidar-bench',-130+.6*123,40+.8*123,200,-.8,.6,rack,nav,true,sampler))
assert(ar.tick==br.tick and ar.time_s==br.time_s and ar.tunnel_ranges.station==br.tunnel_ranges.station
    and #ar.returns==16 and #br.returns==16 and ar.tunnel_ranges.zupt_portal==nil and br.tunnel_ranges.zupt_portal==nil)
for _,part in ipairs({'front','rear'}) do
    for _,key in ipairs({'origin','east','north','up'}) do
        near(ar.tunnel_ranges[part][key],br.tunnel_ranges[part][key],1e-8)
    end
end
for i,a in ipairs(ar.returns) do
    local b=br.returns[i]
    assert(a.azimuth_rad==b.azimuth_rad and a.elevation_rad==b.elevation_rad
        and a.intensity==b.intensity and a.world_hit==nil and b.world_hit==nil)
    near(a.range_m,b.range_m,1e-8)
end
assert(br.world_pose==nil and br.position_enu_m==nil and br.heading_rad==nil and br.site==nil)
local acloud,bcloud=Slice.reconstruct(ar),Slice.reconstruct(br)
for i,a in ipairs(acloud.samples) do
    local b=bcloud.samples[i]
    assert(a.id==b.id and b.id==123*1024+i-1)
    near(a.east,b.east,1e-8);near(a.north,b.north,1e-8);near(a.up,b.up,1e-8)
end
assert(C.record_at_site(world_b,123,'lidar-bench',-130,40,200,0,0,rack,nav,true,
    function() error('missing heading reached sampler') end)==nil)
assert(C.record_at_site(world_a,123,'lidar-bench',163,0,20,0,1,rack,nav,true,
    function() error('outside transformed lane reached sampler') end)==nil)
print('GSA_MTA_TUNNEL_AUTHORED_CAPTURE_PACKET_PASS')

-- The original driveable surface returns h=100 inside the Harbor area.
-- Using the render deck would bias both station ranges and raw beam hits.
local Pose=GSA.tunnel_pose
local ground_a=assert(Pose.bind_authored_ground_track(40,-5,1,0))
local ground_b=assert(Pose.bind_authored_ground_track(-130,40,.6,.8))
assert(Pose.bind_authored_ground_track(0,0,0,0)==nil)
local ga=assert(C.record_on_ground_track(ground_a,123,'lidar-bench',163,-5,0,1,true,rack,nav,true,sampler))
local gb=assert(C.record_on_ground_track(ground_b,123,'lidar-bench',-130+.6*123,40+.8*123,-.8,.6,true,
    rack,nav,true,sampler))
local deck_pose=assert(C.record_at_site(world_a,123,'lidar-bench',163,-5,20-.425,0,1,rack,nav,true,sampler))
local pose,heading=ground_a(163,-5,0,1,true)
assert(pose[1]==500779 and pose[2]==7401820 and pose[3]==100)
near(heading,math.pi/2,1e-12)
for _,key in ipairs({'origin','east','north','up'}) do
    near(ga.tunnel_ranges.front[key],ar.tunnel_ranges.front[key],1e-8)
    near(ga.tunnel_ranges.front[key],gb.tunnel_ranges.front[key],1e-8)
    near(ga.tunnel_ranges.rear[key],gb.tunnel_ranges.rear[key],1e-8)
end
for i,beam in ipairs(ga.returns) do
    near(beam.range_m,ar.returns[i].range_m,1e-8)
    near(beam.range_m,gb.returns[i].range_m,1e-8)
    assert(beam.range_m>deck_pose.returns[i].range_m+0.40)
end
assert(ga.position_enu_m==nil and ga.world_pose==nil and ga.tunnel_ranges.zupt_portal==nil)
local function invalid(x,y,fx,fy,on_ground)
    return C.record_on_ground_track(ground_a,123,'lidar-bench',x,y,fx,fy,on_ground,
        rack,nav,true,function() error('invalid ground sample reached sampler') end)
end
assert(invalid(163,-5,0,1,false)==nil and invalid(163,-5,0,1,nil)==nil
   and invalid(163,-5,0,1,1)==nil and invalid(163,-5,0,0,true)==nil
   and invalid(163,0,0,1,true)==nil)
local at_west=assert(C.record_on_ground_track(ground_a,123,'lidar-bench',40,-5,1,0,true,rack,nil,false,sampler))
assert(at_west.tunnel_ranges.zupt_portal==nil,'grounded is not a standstill')
print('GSA_MTA_TUNNEL_GROUND_TRACK_PACKET_PASS')
