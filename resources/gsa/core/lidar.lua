-- MMS LiDAR scheduling, synthetic raycast acquisition, georeferencing and grid QC (F15 / MMS-05).
-- Acquisition owns surface visibility and truth trajectory; georeferencing uses estimated poses only.
GSA = GSA or {}
local L = {}
GSA.lidar = L
local S, K = GSA.science, GSA.calibration

L.profiles = {
    profiler_l4 = {
        kind = 'profiler',
        channels = 1,
        lines_per_s = 10,
        samples_per_line = 100,
        -- D-14: original numeric façade-facing fan, not a nadir ground profile.
        azimuth_min_rad = -math.pi / 2,
        azimuth_max_rad = math.pi / 2,
        elevation_rad = -0.15,
        max_range_m = 50,
        range_sigma_m = 0.02
    },
    multichannel_l5 = {
        kind = 'multichannel',
        channels = 8,
        revs_per_s = 5,
        azimuths_per_rev = 100,
        elev_min_rad = math.rad(-15),
        elev_max_rad = math.rad(15),
        max_range_m = 80,
        range_sigma_m = 0.01
    }
}

L.materials = {
    asphalt = {return_prob = 0.8, transmission = 0},
    concrete = {return_prob = 0.9, transmission = 0},
    metal = {return_prob = 0.7, transmission = 0},
    glass = {return_prob = 0.1, transmission = 0.7},
    water = {return_prob = 0.05, transmission = 0},
    vegetation = {return_prob = 0.6, transmission = 0.4}
}

local function finite(x) return type(x) == 'number' and x == x and math.abs(x) < math.huge end
local function dot3(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function norm3(a) return math.sqrt(dot3(a, a)) end
local function unit3(a)
    local n = norm3(a)
    if not finite(n) or n <= 1e-12 then return nil end
    return {a[1] / n, a[2] / n, a[3] / n}
end
local function resolveProfile(profile)
    if type(profile) == 'string' then return assert(L.profiles[profile], 'unknown LiDAR profile: ' .. profile) end
    assert(type(profile) == 'table' and (profile.kind == 'profiler' or profile.kind == 'multichannel'), 'invalid LiDAR profile')
    return profile
end

-- Physical-time half-open [t_start_s, t_end_s) scheduler independent of frame rate.
function L.schedule(profile_or_name, t_start_s, t_end_s)
    local p = resolveProfile(profile_or_name)
    assert(finite(t_start_s) and finite(t_end_s) and t_start_s >= 0 and t_end_s >= t_start_s, 'invalid schedule window')
    local rate = p.kind == 'profiler' and (p.lines_per_s * p.samples_per_line) or (p.revs_per_s * p.azimuths_per_rev)
    local dt = 1 / rate
    local k_start = math.ceil((t_start_s / dt) - 1e-12)
    local k_end = math.ceil((t_end_s / dt) - 1e-12) - 1
    local rays = {}
    for k = k_start, k_end do
        local t = k * dt
        if p.kind == 'profiler' then
            local sample = k % p.samples_per_line
            local f = p.samples_per_line == 1 and 0.5 or sample / (p.samples_per_line - 1)
            local az = (f - .5) * (p.azimuth_max_rad - p.azimuth_min_rad) + (p.azimuth_min_rad + p.azimuth_max_rad) * .5
            local ce = math.cos(p.elevation_rad)
            rays[#rays + 1] = {
                id = string.format('p-%d-1', k),
                time_s = t,
                channel = 1,
                direction_sensor = unit3({ce * math.cos(az), ce * math.sin(az), math.sin(p.elevation_rad)})
            }
        else
            local azIdx = k % p.azimuths_per_rev
            local az = 2 * math.pi * (azIdx / p.azimuths_per_rev)
            for ch = 1, p.channels do
                local f = p.channels == 1 and 0.5 or (ch - 1) / (p.channels - 1)
                local elev = p.elev_min_rad + f * (p.elev_max_rad - p.elev_min_rad)
                local ce = math.cos(elev)
                rays[#rays + 1] = {
                    id = string.format('m-%d-%d', k, ch),
                    time_s = t,
                    channel = ch,
                    direction_sensor = {ce * math.sin(az), ce * math.cos(az), math.sin(elev)}
                }
            end
        end
    end
    return rays
end

local function intersectBox(origin, dir, box, t_min, t_max)
    local lo, hi = t_min, t_max
    local enterAxis, enterSign = 0, 0
    for axis = 1, 3 do
        if math.abs(dir[axis]) < 1e-12 then
            if origin[axis] < box.min[axis] or origin[axis] > box.max[axis] then return nil end
        else
            local inv = 1 / dir[axis]
            local a = (box.min[axis] - origin[axis]) * inv
            local b = (box.max[axis] - origin[axis]) * inv
            local sign = -1
            if a > b then a, b = b, a; sign = 1 end
            if a > lo then lo = a; enterAxis = axis; enterSign = sign end
            if b < hi then hi = b end
            if lo > hi then return nil end
        end
    end
    if enterAxis == 0 or lo <= t_min or lo > t_max then return nil end
    local n = {0, 0, 0}
    n[enterAxis] = enterSign
    return lo, n
end

local function intersectPlane(origin, dir, plane, t_min, t_max)
    local n = unit3(plane.normal)
    if not n then return nil end
    local denom = dot3(dir, n)
    if math.abs(denom) < 1e-12 then return nil end
    local t = dot3(S.sub(plane.point, origin), n) / denom
    if t <= t_min or t > t_max then return nil end
    if plane.bounds then
        local pt = S.add(origin, S.scale(dir, t))
        local lo, hi = plane.bounds.min, plane.bounds.max
        for axis = 1, 3 do
            if pt[axis] < lo[axis] - 1e-7 or pt[axis] > hi[axis] + 1e-7 then return nil end
        end
    end
    if denom > 0 then n = {-n[1], -n[2], -n[3]} end
    return t, n
end

local function closestHit(origin, dir, surfaces, t_min, t_max)
    local bestT, bestN, bestSurf
    for _, surf in ipairs(surfaces or {}) do
        local t, n
        if surf.kind == 'box' then
            t, n = intersectBox(origin, dir, surf, t_min, t_max)
        elseif surf.kind == 'plane' then
            t, n = intersectPlane(origin, dir, surf, t_min, t_max)
        end
        if t and (not bestT or t < bestT) then
            bestT, bestN, bestSurf = t, n, surf
        end
    end
    if not bestT then return nil end
    return {t = bestT, normal = bestN, surface = bestSurf}
end

-- Geometry only, in metres: useful to native server samplers that do not
-- have access to client streaming or a visual-scene collision callback.
function L.first_surface_hit(origin, direction, surfaces, max_range_m)
    assert(type(origin) == 'table' and type(direction) == 'table'
        and finite(max_range_m) and max_range_m > 0, 'invalid LiDAR ray')
    for axis=1,3 do
        assert(finite(origin[axis]) and finite(direction[axis]), 'nonfinite LiDAR ray')
    end
    local unit = assert(unit3(direction), 'zero LiDAR ray direction')
    local hit = closestHit(origin, unit, surfaces, 1e-6, max_range_m)
    if not hit then return nil end
    return {distance_m=hit.t, normal_enu=hit.normal, surface_id=hit.surface.id}
end

function L.acquire(profile_or_name, truth_trajectory, truth_mount, surfaces, rays, options)
    local p = resolveProfile(profile_or_name)
    local opts = options or {}
    local maxRange = p.max_range_m * (opts.rain and 0.8 or 1.0)
    local rng = opts.rng
    local returns = {}
    for _, ray in ipairs(rays) do
        local origin = K.georeference(truth_trajectory, truth_mount, {0, 0, 0}, ray.time_s)
        local tip = origin and K.georeference(truth_trajectory, truth_mount, ray.direction_sensor, ray.time_s)
        if not origin or not tip then
            returns[#returns + 1] = {
                id = ray.id .. ':drop',
                ray_id = ray.id,
                channel = ray.channel,
                time_s = ray.time_s,
                dropped = true,
                reason = 'pose_unavailable'
            }
        else
            local dir = unit3(S.sub(tip, origin))
            local tMin = 1e-6
            local energy = 1.0
            for retNum = 1, 3 do
                local hit = dir and closestHit(origin, dir, surfaces, tMin, maxRange)
                if not hit then break end
                local mat = assert(L.materials[hit.surface.material or 'concrete'], 'unknown surface material')
                local cosTheta = math.abs(dot3(dir, hit.normal))
                local prob = energy * mat.return_prob * math.max(0.1, cosTheta)
                -- A false stochastic result is final; deterministic bench
                -- detection is used only when no RNG was supplied.
                local detected
                if rng then
                    detected = rng:uniform() <= prob
                else
                    detected = prob >= 0.05
                end
                if detected then
                    local noise = (rng and opts.noise ~= false) and (p.range_sigma_m * rng:normal()) or 0
                    local measRange = hit.t + noise
                    if measRange > 0 and measRange <= maxRange then
                        returns[#returns + 1] = {
                            id = string.format('%s:r%d', ray.id, retNum),
                            ray_id = ray.id,
                            channel = ray.channel,
                            time_s = ray.time_s,
                            direction_sensor = {ray.direction_sensor[1], ray.direction_sensor[2], ray.direction_sensor[3]},
                            range_m = measRange,
                            intensity = math.min(1, prob),
                            return_number = retNum
                        }
                    end
                end
                if mat.transmission > 0 then
                    energy = energy * mat.transmission
                    if energy < 0.1 then break end
                    tMin = hit.t + 0.01
                else
                    break
                end
            end
        end
    end
    return returns
end

-- Validate the stored raw measurement before multiplying it into sensor coordinates.
-- A zero, missing or non-finite ray/range is not an observed position.
local function valid_raw_return(r)
    local d = r.direction_sensor
    if not finite(r.range_m) or r.range_m <= 0 or type(d) ~= 'table' or #d ~= 3 then return false end
    for i=1,3 do if not finite(d[i]) then return false end end
    local n = norm3(d)
    return finite(n) and n > 1e-12
end

function L.georeference(returns, estimated_trajectory, estimated_mount)
    local out = {}
    for _, r in ipairs(returns) do
        if r.dropped then
            out[#out + 1] = {id = r.id, valid = false, reason = r.reason or 'dropped'}
        elseif not valid_raw_return(r) then
            out[#out + 1] = {id = r.id, valid = false, reason = 'invalid_return'}
        else
            local pt, err = K.georeference(
                estimated_trajectory,
                estimated_mount,
                S.scale(r.direction_sensor, r.range_m),
                r.time_s
            )
            if pt then
                out[#out + 1] = {
                    id = r.id,
                    valid = true,
                    enu_m = pt,
                    time_s = r.time_s,
                    intensity = r.intensity,
                    return_number = r.return_number
                }
            else
                out[#out + 1] = {id = r.id, valid = false, reason = err or 'outside_trajectory'}
            end
        end
    end
    return out
end

-- Presentation-only decimation; never alters source points or grid QC.
function L.lod_preview(points, stride)
    local step = math.max(1, math.floor(stride or 1))
    local out = {}
    for i = 1, #points, step do
        if points[i].valid then out[#out + 1] = points[i] end
    end
    return out
end

function L.evaluate_grid(points, grid_spec)
    assert(type(grid_spec) == 'table' and finite(grid_spec.origin_e) and finite(grid_spec.origin_n)
        and grid_spec.cols >= 1 and grid_spec.rows >= 1, 'invalid grid spec')
    local size = grid_spec.cell_size_m or 1
    local target = grid_spec.target_density_pts_m2 or 5
    local counts = {}
    for r = 1, grid_spec.rows do
        counts[r] = {}
        for c = 1, grid_spec.cols do counts[r][c] = 0 end
    end
    local seen = {}
    local distinct = 0
    for _, pt in ipairs(points) do
        if pt.valid and pt.id and not seen[pt.id] then
            local col = math.floor((pt.enu_m[1] - grid_spec.origin_e) / size) + 1
            local row = math.floor((pt.enu_m[2] - grid_spec.origin_n) / size) + 1
            if col >= 1 and col <= grid_spec.cols and row >= 1 and row <= grid_spec.rows then
                seen[pt.id] = true
                counts[row][col] = counts[row][col] + 1
                distinct = distinct + 1
            end
        end
    end
    local cellArea = size * size
    local covered, densityMet = 0, 0
    local totalCells = grid_spec.cols * grid_spec.rows
    for r = 1, grid_spec.rows do
        for c = 1, grid_spec.cols do
            local n = counts[r][c]
            if n > 0 then covered = covered + 1 end
            if n / cellArea >= target then densityMet = densityMet + 1 end
        end
    end
    return {
        total_cells = totalCells,
        covered_cells = covered,
        coverage = covered / totalCells,
        density_met_cells = densityMet,
        density_met_fraction = densityMet / totalCells,
        distinct_points = distinct,
        cell_counts = counts
    }
end
