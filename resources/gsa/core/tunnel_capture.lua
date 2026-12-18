-- One original HIST-06 science scan slice, separated from buffering and custody.
-- A server-owned pulse sampler supplies measured returns; this does not author
-- map geometry, choose a vehicle profile, or offer/settle a mission.
GSA = GSA or {}
local Capture = {}
GSA.tunnel_capture = Capture
local S = GSA.science

-- LidarProfile L4/L5/L6 and the original 60 Hz city science path.
local azimuths, hz = 100, 60
local profiles = {
    ['lidar-bench']={channels=1, slices=6, max_range_m=50, range_sigma_m=0.02},
    ['lidar-l5']={channels=16, slices=12, max_range_m=80, range_sigma_m=0.01},
    ['lidar-l6']={channels=32, slices=12, max_range_m=120, range_sigma_m=0.005},
}

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

function Capture.sweep(profile_id, tick)
    local p = assert(profiles[profile_id], 'unknown original LiDAR profile')
    assert(finite(tick) and tick >= 1 and tick < 2^43 and tick % 1 == 0, 'invalid LiDAR tick')
    local slice = tick % p.slices
    local first = math.floor(slice * azimuths / p.slices)
    local stop = math.floor((slice + 1) * azimuths / p.slices)
    local rays = {}
    for ch=0,p.channels-1 do
        local el = p.channels == 1 and -0.15
            or math.rad(-15) + ch/(p.channels-1) * (math.rad(15)-math.rad(-15))
        local ce = math.cos(el)
        for az=first,stop-1 do
            local angle = p.channels == 1 and (az/(azimuths-1)-0.5)*math.pi or 2*math.pi*az/azimuths
            rays[#rays+1] = {azimuth_rad=angle, elevation_rad=el, channel=ch, azimuth_index=az,
                direction_sensor={ce*math.cos(angle),ce*math.sin(angle),math.sin(el)}}
        end
    end
    return rays
end

-- A shared sensor sweep: only the server simulation callback sees the
-- physical ray. Returned rows carry measured polar data, not world hits.
function Capture.measure_pulses(tick, profile_id, at, yaw_rad, mount, rain, sample_pulse)
    local p = assert(profiles[profile_id], 'unknown original LiDAR profile')
    local yaw = {0,0,math.sin(yaw_rad/2),math.cos(yaw_rad/2)}
    local source_enu = S.add(at, S.rotate(yaw, mount.lever_arm_body_m))
    local optical_to_enu = S.compose_rotation(yaw,mount.sensor_to_body_xyzw)
    local time = tick / hz
    local returns = {}
    for _,ray in ipairs(Capture.sweep(profile_id,tick)) do
        local world = S.rotate(optical_to_enu,ray.direction_sensor)
        local pulse = sample_pulse(source_enu,world,p.max_range_m,p.range_sigma_m,rain,ray.channel,ray.azimuth_index,time)
        assert(GSA.tunnel_slice.valid_return_array(pulse, 0, 3), 'invalid measured pulse')
        for _,observed in ipairs(pulse) do
            assert(GSA.tunnel_slice.valid_measurement(observed), 'invalid measured LiDAR return')
            returns[#returns+1] = {azimuth_rad=ray.azimuth_rad,elevation_rad=ray.elevation_rad,
                range_m=observed.range_m,intensity=observed.intensity,
                number=observed.number,total=observed.total,rain=observed.rain}
        end
    end
    return returns
end

function Capture.record(tick, profile_id, at, yaw_rad, rack, nav_state, weather_rain, sample_pulse)
    assert(profiles[profile_id], 'unknown original LiDAR profile')
    local nav = nav_state and GSA.navigation.stationary_evidence(nav_state)
    local ranges = GSA.tunnel_pose.capture(at, yaw_rad, tick, nav)
    if not ranges then return nil end
    assert(type(sample_pulse) == 'function' and type(weather_rain) == 'boolean'
        and type(rack) == 'table' and type(rack.calibrated) == 'boolean'
        and GSA.tunnel_slice.valid_mount(rack.estimate) and GSA.tunnel_slice.valid_mount(rack.physical),
        'invalid tunnel capture sampler or rack')
    local under_roof = at[1] > 500680 and at[1] < 500880 and math.abs(at[2]-7401820) <= 5
    local returns = Capture.measure_pulses(tick,profile_id,at,yaw_rad,rack.physical,
        weather_rain and not under_roof,sample_pulse)
    if #returns == 0 then return nil end
    local time = tick / hz
    -- Copy calibrated parameters and raw returns; no truth pose or map hits leave capture.
    local estimate = rack.estimate
    return {tick=tick,time_s=time,profile_id=profile_id,rack_calibrated=rack.calibrated,
        tunnel_ranges=ranges,returns=returns,mount={time_offset_s=estimate.time_offset_s,
            lever_arm_body_m={estimate.lever_arm_body_m[1],estimate.lever_arm_body_m[2],estimate.lever_arm_body_m[3]},
            sensor_to_body_xyzw={estimate.sensor_to_body_xyzw[1],estimate.sensor_to_body_xyzw[2],
                estimate.sensor_to_body_xyzw[3],estimate.sensor_to_body_xyzw[4]}}}
end

-- Server-only entry point for a future authored tunnel, not the radar
-- rehearsal. Only the original measured range/pulse packet may leave capture.
function Capture.record_at_site(site,tick,profile_id,x,y,z,forward_x,forward_y,rack,nav_state,weather_rain,sample_pulse)
    if type(site)~='function' then return nil end
    local at,yaw=site(x,y,z,forward_x,forward_y)
    if not at then return nil end
    return Capture.record(tick,profile_id,at,yaw,rack,nav_state,weather_rain,sample_pulse)
end

-- Server-only equivalent of the original terrain-following vehicle
-- reference. Do not call with an inferred/client-asserted ground flag.
-- Grounded only gates pose choice; it never supplies navigation evidence.
function Capture.record_on_ground_track(track,tick,profile_id,x,y,forward_x,forward_y,grounded,
        rack,nav_state,weather_rain,sample_pulse)
    if type(track)~='function' or grounded~=true then return nil end
    local at,yaw=track(x,y,forward_x,forward_y,grounded)
    if not at then return nil end
    return Capture.record(tick,profile_id,at,yaw,rack,nav_state,weather_rain,sample_pulse)
end
