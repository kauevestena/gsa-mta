-- Reconstruct one calibrated HIST-06 LiDAR slice from captured observations.
-- This is not a capture path or a custody, approval, or payment decision.
GSA = GSA or {}
local Slice = {}
GSA.tunnel_slice = Slice

local slots, ticks_per_second = 1024, 60
-- IDs must remain exact on MTA/Lua 5.1's double-precision numbers.
local max_tick = 2^43 - 1
local profiles = {['lidar-bench']=true, ['lidar-l5']=true, ['lidar-l6']=true}

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function integer(x, min, max)
    return finite(x) and x >= min and x <= max and x % 1 == 0
end

local function vector(v, n)
    if type(v) ~= 'table' or #v ~= n then return false end
    for i=1,n do if not finite(v[i]) then return false end end
    return true
end

function Slice.reconstruct(s)
    assert(type(s) == 'table' and integer(s.tick, 1, max_tick)
        and s.time_s == s.tick / ticks_per_second
        and profiles[s.profile_id] and s.rack_calibrated == true, 'invalid calibrated HIST-06 slice')
    local mount, returns = s.mount, s.returns
    assert(type(mount) == 'table' and vector(mount.lever_arm_body_m, 3)
        and vector(mount.sensor_to_body_xyzw, 4) and mount.time_offset_s == 0, 'invalid captured LiDAR mount')
    local norm2 = 0
    for i=1,4 do norm2 = norm2 + mount.sensor_to_body_xyzw[i]^2 end
    assert(finite(norm2) and norm2 > 0, 'invalid captured mount quaternion')
    assert(type(returns) == 'table' and #returns >= 1 and #returns <= slots, 'invalid HIST-06 return count')
    for i in pairs(returns) do
        assert(integer(i, 1, #returns), 'invalid return array index')
    end

    -- Neither a stored pose nor an independent check plate is an input.
    local pose = GSA.tunnel_pose.solve(s.tunnel_ranges, s.time_s)
    local input = {trajectory={pose}, estimated_time_offset_s=0,
        lever_arm_body_m=mount.lever_arm_body_m, sensor_to_body_xyzw=mount.sensor_to_body_xyzw}
    local samples = {}
    for i=1,#returns do
        local r = returns[i]
        assert(type(r) == 'table' and finite(r.azimuth_rad) and finite(r.elevation_rad)
            and finite(r.range_m) and r.range_m > 0 and finite(r.intensity)
            and r.intensity >= 0 and r.intensity <= 1 and integer(r.total, 1, 3)
            and integer(r.number, 1, r.total) and type(r.rain) == 'boolean', 'invalid measured LiDAR return')
        local cos_el = math.cos(r.elevation_rad)
        input.sensor_point_m = {r.range_m * cos_el * math.cos(r.azimuth_rad),
            r.range_m * cos_el * math.sin(r.azimuth_rad), r.range_m * math.sin(r.elevation_rad)}
        local p = assert(GSA.science.transform(input, s.time_s))
        assert(finite(p[1]) and finite(p[2]) and finite(p[3]), 'nonfinite reconstructed LiDAR point')
        samples[i] = {id=s.tick*slots+i-1, east=p[1], north=p[2], up=p[3], time_s=s.time_s,
            intensity=r.intensity, number=r.number, rain=r.rain}
    end
    return {tick=s.tick, rack_calibrated=true, tunnel_ranges=true,
        zupt_portal=pose.zupt_portal, samples=samples}
end
