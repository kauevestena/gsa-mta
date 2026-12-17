-- Isolated original L4 worksite slice writer. A ray adapter measures pulses;
-- no route, evidence transfer, custody, or campaign state is activated here.
GSA = GSA or {}
local Capture = {}
GSA.port_works_capture = Capture
local Geometry, Ranges = GSA.port_works_geometry, GSA.port_works_range
local Polar, Sweep, Science = GSA.tunnel_slice, GSA.tunnel_capture, GSA.science
local profile, hz, nominal_range, ray_limit, sigma = 'lidar-bench', 60, 50, 6, 0.02

function Capture.record(tick, position, heading, rack, wet, sample_pulse)
    if not Geometry.is_survey_lane(position) then return nil end
    local ranges = Ranges.observe(position,heading,tick)
    if not ranges then return nil end
    assert(type(sample_pulse)=='function' and type(wet)=='boolean' and type(rack)=='table'
        and type(rack.calibrated)=='boolean' and Polar.valid_mount(rack.physical)
        and Polar.valid_mount(rack.estimate),'invalid worksite capture mount or sampler')
    local yaw={0,0,math.sin(heading/2),math.cos(heading/2)}
    local source=Science.add(position,Science.rotate(yaw,rack.physical.lever_arm_body_m))
    local optical=Science.compose_rotation(yaw,rack.physical.sensor_to_body_xyzw)
    local time=tick/hz
    local returns={}
    for _,ray in ipairs(Sweep.sweep(profile,tick)) do
        local direction=Science.rotate(optical,ray.direction_sensor)
        -- The ray query stops at six metres, but the original detector
        -- still receives the L4 nominal range for noise and rain returns.
        -- Keep those limits separate, then filter the measured distance.
        local pulse=sample_pulse(source,direction,nominal_range,ray_limit,sigma,wet,
            ray.channel,ray.azimuth_index,time)
        assert(Polar.valid_return_array(pulse,0,3),'invalid worksite measured pulse')
        for _,r in ipairs(pulse) do
            assert(Polar.valid_measurement(r),'invalid worksite measured return')
            if r.range_m<=ray_limit then
                returns[#returns+1]={azimuth_rad=ray.azimuth_rad,elevation_rad=ray.elevation_rad,
                    range_m=r.range_m,intensity=r.intensity,number=r.number,total=r.total,rain=r.rain}
            end
        end
    end
    if #returns==0 then return nil end
    local m=rack.estimate
    return {tick=tick,time_s=time,profile_id=profile,rack_calibrated=rack.calibrated,worksite_ranges=ranges,
        returns=returns,mount={time_offset_s=m.time_offset_s,
            lever_arm_body_m={m.lever_arm_body_m[1],m.lever_arm_body_m[2],m.lever_arm_body_m[3]},
            sensor_to_body_xyzw={m.sensor_to_body_xyzw[1],m.sensor_to_body_xyzw[2],m.sensor_to_body_xyzw[3],m.sensor_to_body_xyzw[4]}}}
end
