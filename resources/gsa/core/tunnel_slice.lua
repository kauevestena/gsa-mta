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

function Slice.valid_mount(mount)
    if type(mount) ~= 'table' or not vector(mount.lever_arm_body_m, 3)
        or not vector(mount.sensor_to_body_xyzw, 4) or mount.time_offset_s ~= 0 then return false end
    local norm2 = 0
    for i=1,4 do norm2 = norm2 + mount.sensor_to_body_xyzw[i]^2 end
    return finite(norm2) and norm2 > 0
end

function Slice.valid_return_array(returns, min, max)
    if type(returns) ~= 'table' or #returns < min or #returns > max then return false end
    local count = 0
    for i in pairs(returns) do
        if not integer(i, 1, #returns) then return false end
        count = count + 1
    end
    return count == #returns
end

function Slice.valid_measurement(r)
    return type(r) == 'table' and finite(r.range_m) and r.range_m > 0 and finite(r.intensity)
        and r.intensity >= 0 and r.intensity <= 1 and integer(r.total, 1, 3)
        and integer(r.number, 1, r.total) and type(r.rain) == 'boolean'
end

function Slice.valid_calibrated_header(s)
    return type(s) == 'table' and integer(s.tick, 1, max_tick)
        and s.time_s == s.tick / ticks_per_second
        and profiles[s.profile_id] and s.rack_calibrated == true
end

function Slice.reconstruct(s)
    assert(Slice.valid_calibrated_header(s), 'invalid calibrated HIST-06 slice')
    assert(Slice.valid_mount(s.mount), 'invalid captured LiDAR mount')
    assert(Slice.valid_return_array(s.returns, 1, slots), 'invalid HIST-06 return count')

    -- Neither a stored pose nor an independent check plate is an input.
    local pose = GSA.tunnel_pose.solve(s.tunnel_ranges, s.time_s)
    return {tick=s.tick, rack_calibrated=true, tunnel_ranges=true,
        zupt_portal=pose.zupt_portal, samples=Slice.project_returns(s,pose)}
end

-- Shared projection for already validated headers, mounts and solved poses.
-- Each mission owns its raw positioning observation and gating.
function Slice.prepare_return_projection(s, pose)
    local mount, returns = s.mount, s.returns
    local tick, time, count = s.tick, s.time_s, #returns
    local transform=GSA.science.prepare_fixed_pose_transform(pose,mount.lever_arm_body_m,mount.sensor_to_body_xyzw)
    return function(first,last)
        if first==1 and last==0 and count==0 then return {} end
        assert(integer(first,1,count) and integer(last,first,count),'invalid return window')
        local samples = {}
        for i=first,last do
            local r = returns[i]
            assert(Slice.valid_measurement(r) and finite(r.azimuth_rad) and finite(r.elevation_rad),
                'invalid measured LiDAR return')
            local cos_el = math.cos(r.elevation_rad)
            local p = transform({r.range_m * cos_el * math.cos(r.azimuth_rad),
                r.range_m * cos_el * math.sin(r.azimuth_rad), r.range_m * math.sin(r.elevation_rad)})
            assert(finite(p[1]) and finite(p[2]) and finite(p[3]), 'nonfinite reconstructed LiDAR point')
            samples[i-first+1] = {id=tick*slots+i-1, east=p[1], north=p[2], up=p[3], time_s=time,
                intensity=r.intensity, number=r.number, rain=r.rain}
        end
        return samples
    end
end

function Slice.project_returns(s, pose)
    return Slice.prepare_return_projection(s, pose)(1,#s.returns)
end
