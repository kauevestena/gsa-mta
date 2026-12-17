-- A server-sampled HIST-07 record, before pending LiDAR storage or
-- offload. The caller owns vehicle authorization, enabling and speed cap.
GSA = GSA or {}
local Capture = {}
GSA.viaduct_capture = Capture
local Range = assert(GSA.viaduct_field_range)
local Sweep = assert(GSA.tunnel_capture)
local Science = assert(GSA.science)
local profiles = {
    kombi={id='lidar-bench',up=2.0},
    pickup={id='lidar-l5',up=2.0},
    van={id='lidar-l6',up=2.4},
}
local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

function Capture.record(tick, vehicle, position, heading_rad, rack_error_rad, calibrated, raining, sample_pulse)
    local profile = profiles[vehicle]
    if not profile then return nil end
    local ranges = Range.capture(position,heading_rad,tick)
    if not ranges then return nil end
    assert(finite(rack_error_rad) and type(calibrated) == 'boolean'
        and type(raining) == 'boolean' and type(sample_pulse) == 'function',
        'invalid viaduct capture conditions')

    local ideal = {0,math.sin(-math.pi/4),0,math.cos(-math.pi/4)}
    local physical = Science.compose_rotation(
        {0,0,math.sin(rack_error_rad/2),math.cos(rack_error_rad/2)},ideal)
    -- Original recorder masks rain under the tunnel roof only. This viaduct
    -- lane is well outside that footprint; don't silently drop its rain.
    local returns = Sweep.measure_pulses(tick,profile.id,position,heading_rad,
        {lever_arm_body_m={0,0,profile.up},sensor_to_body_xyzw=physical,time_offset_s=0},
        raining,sample_pulse)
    if #returns == 0 then return nil end
    return {tick=tick,time_s=tick/60,profile_id=profile.id,rack_calibrated=calibrated,
        viaduct_ranges=ranges,returns=returns,
        mount={lever_arm_body_m={0,0,profile.up},sensor_to_body_xyzw=ideal,time_offset_s=0}}
end
