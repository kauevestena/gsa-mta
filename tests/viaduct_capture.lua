local resource=assert(arg[1])
for _,p in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range',
    'viaduct_lidar_slice','tunnel_capture','viaduct_capture'}) do
    dofile(resource..'/core/'..p..'.lua')
end
local Capture, Replay, J=GSA.viaduct_capture,GSA.viaduct_lidar_slice,GSA.codec
local at, heading, rack_error={500645,7401199.2,100.4},.31,.17
local function near(x,y) assert(math.abs(x-y)<1e-7,string.format('%.9f != %.9f',x,y)) end
local function never() error('ineligible lane or vehicle sampled a pulse') end
assert(not Capture.record(120,'sedan',at,heading,0,true,false,never))
assert(not Capture.record(120,'kombi',{500645,7401200,103},heading,0,true,false,never))
assert(not Capture.record(120,'kombi',{500619.99,7401200,100},heading,0,true,false,never))

local profiles={{'kombi','lidar-bench',2.0,1,6,50,.02},
    {'pickup','lidar-l5',2.0,16,12,80,.01},{'van','lidar-l6',2.4,32,12,120,.005}}
for _,p in ipairs(profiles) do
    local total,tick,rain=0,120,p[1]~='kombi'
    local n=math.floor(100/p[5])
    local original_at=J.encode(at)
    local record=assert(Capture.record(tick,p[1],at,heading,rack_error,true,rain,
        function(src, direction, range, sigma, weather, channel, azimuth, timestamp)
            near(src[1],at[1]); near(src[2],at[2]); near(src[3],at[3]+p[3])
            assert(range==p[6] and sigma==p[7] and weather==rain and timestamp==2)
            assert(channel==math.floor(total/n) and azimuth==total%n)
            local az=p[4]==1 and (azimuth/99-.5)*math.pi or 2*math.pi*azimuth/100
            local el=p[4]==1 and -.15 or math.rad(-15+30*channel/(p[4]-1))
            local x,y,z=-math.sin(el),math.cos(el)*math.sin(az),math.cos(el)*math.cos(az)
            local heading_true=heading+rack_error
            near(direction[1],x*math.cos(heading_true)-y*math.sin(heading_true))
            near(direction[2],x*math.sin(heading_true)+y*math.cos(heading_true))
            near(direction[3],z)
            total=total+1
            if total>1 then return {} end
            return {{range_m=12,intensity=.4,total=1,number=1,rain=rain,hit_enu={0,0,0}}}
        end))
    assert(total==n*p[4] and J.encode(at)==original_at)
    assert(record.profile_id==p[2] and record.rack_calibrated and record.time_s==2)
    assert(record.viaduct_ranges.corridor=='port_viaduct' and record.viaduct_ranges.station==2
        and record.viaduct_ranges.zupt_portal==nil and record.tunnel_ranges==nil and record.pose==nil)
    assert(record.returns[1].range_m==12 and record.returns[1].hit_enu==nil)
    near(record.mount.lever_arm_body_m[3],p[3])
    near(record.mount.sensor_to_body_xyzw[2],-math.sqrt(.5))
    near(record.mount.sensor_to_body_xyzw[3],0)
    local replay=Replay.reconstruct(record)
    assert(#replay.samples==1 and replay.samples[1].id==tick*1024 and replay.samples[1].spurious_rain==rain)
end
assert(not Capture.record(120,'kombi',at,heading,0,true,false,function() return {} end))
local uncalibrated=assert(Capture.record(120,'kombi',at,heading,.1,false,false,
    function() return {{range_m=4,intensity=.4,total=1,number=1,rain=false}} end))
local protected=assert(Replay.replay_already_protected_batches({{id='protected-1',slices={uncalibrated}}}))
assert(#protected.samples==0 and protected.batch_ids[1]=='protected-1')
print('GSA_MTA_VIADUCT_CAPTURE_PASS three vehicle profiles, separate physical and saved mounts, no delivery')
