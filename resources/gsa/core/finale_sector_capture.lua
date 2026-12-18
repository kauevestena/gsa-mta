-- One original finale acquisition slice in isolation. Only the server
-- adapters see the physical pose; this does not append, offload or settle it.
GSA = GSA or {}
local C = {}
GSA.finale_sector_capture = C
local Geometry, Field, Range = GSA.finale_sector_geometry, GSA.finale_sector_field, GSA.finale_sector_range
local Camera, Science, Sweep, Polar = GSA.finale_sector_camera, GSA.science, GSA.tunnel_capture, GSA.tunnel_slice
local hz, profile, query_range, range_sigma = 60, 'lidar-l6', 5, .005
local half_sqrt = math.sqrt(.5)
local tilt = {0,half_sqrt,0,half_sqrt}

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function yaw(alpha)
    return {0,0,math.sin(alpha/2),math.cos(alpha/2)}
end

function C.record(state, at, heading, tick, rack, weather, sample_pulse, first_camera_hit)
    local sector = Field.collect_sector(state,at)
    if not sector or state.lidar_enabled ~= true then return nil end
    local ranges = Range.observe(sector,at,heading,tick)
    if not ranges then return nil end
    assert(type(rack)=='table' and type(rack.calibrated)=='boolean' and finite(rack.yaw_error_rad)
        and type(weather)=='table' and type(weather.lidar_raining)=='boolean'
        and type(sample_pulse)=='function' and type(first_camera_hit)=='function','invalid finale acquisition adapters')
    local time = tick/hz
    local pose = Range.solve(ranges,time)
    local anchors = Geometry.anchors(sector)
    local body = yaw(heading)
    local mount = {lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,half_sqrt,0,half_sqrt},time_offset_s=0}
    local source = Science.add(at,Science.rotate(body,mount.lever_arm_body_m))
    local physical = Science.compose_rotation(body,Science.compose_rotation(yaw(rack.yaw_error_rad),tilt))
    local project = Science.prepare_fixed_pose_transform(pose,mount.lever_arm_body_m,mount.sensor_to_body_xyzw)
    local rows = {}
    local effective_range = weather.lidar_raining and 96 or 120
    for _,ray in ipairs(Sweep.sweep(profile,tick)) do
        if ray.channel % 2 == 0 then
            local pulse = sample_pulse(source,Science.rotate(physical,ray.direction_sensor),
                effective_range,query_range,range_sigma,weather.lidar_raining,ray.channel,ray.azimuth_index,time)
            assert(Polar.valid_return_array(pulse,0,3),'invalid finale measured pulse')
            for _,return_row in ipairs(pulse) do
                assert(Polar.valid_measurement(return_row),'invalid finale measured return')
                if return_row.range_m <= query_range then
                    local r, d = return_row.range_m, ray.direction_sensor
                    local point = project({r*d[1],r*d[2],r*d[3]})
                    -- The original clips estimated positions, not hit or vehicle truth.
                    if point[1] >= anchors.start[1]-.05 and point[1] <= anchors.finish[1]+.05
                            and math.abs(point[2]-anchors.start[2]) <= anchors.view_half_width_m+.05 then
                        rows[#rows+1] = {azimuth_rad=ray.azimuth_rad,elevation_rad=ray.elevation_rad,
                            range_m=r,intensity=return_row.intensity,number=return_row.number,
                            total=return_row.total,rain=return_row.rain}
                    end
                end
            end
        end
    end
    local frame = Camera.observe(state,at,tick,ranges,weather.lens_obstruction,weather.rain_intensity,first_camera_hit)
    if #rows == 0 and not frame then return nil end
    return {tick=tick,time_s=time,profile_id=profile,rack_calibrated=rack.calibrated,
        finale_ranges=ranges,mount=mount,returns=rows,pavement_frame=frame}
end
