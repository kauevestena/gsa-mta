local root = assert(arg[1])
for _, m in ipairs({'codec', 'science', 'navigation', 'calibration', 'lidar'}) do
    dofile(root .. '/core/' .. m .. '.lua')
end
local L, K = GSA.lidar, GSA.calibration
local function near(a, b, tol)
    assert(math.abs(a - b) <= (tol or 1e-6), tostring(a) .. ' != ' .. tostring(b))
end

-- Analytical plane range & georeferencing within 1e-6 m.
local mount = K.mount_params({0, 0, 1.5}, {0, 0, 0}, 0, {0, 0, 0, 1})
local traj = {
    {time_s = 0, position_enu_m = {0, 0, 0}, body_to_map_xyzw = {0, 0, 0, 1}},
    {time_s = 2, position_enu_m = {12, 0, 0}, body_to_map_xyzw = {0, 0, 0, 1}}
}
local ground = {
    {kind = 'plane', point = {0, 0, 0}, normal = {0, 0, 1}, material = 'asphalt'}
}
local singleRay = {{id = 'nadir-1', time_s = 1.0, channel = 1, direction_sensor = {0, 0, -1}}}
local rawNadir = L.acquire('profiler_l4', traj, mount, ground, singleRay)
assert(#rawNadir == 1 and rawNadir[1].enu_m == nil and rawNadir[1].normal == nil)
near(rawNadir[1].range_m, 1.5, 1e-9)
local ptsNadir = L.georeference(rawNadir, traj, mount)
assert(#ptsNadir == 1 and ptsNadir[1].valid)
near(ptsNadir[1].enu_m[1], 6.0, 1e-9)
near(ptsNadir[1].enu_m[2], 0.0, 1e-9)
near(ptsNadir[1].enu_m[3], 0.0, 1e-9)
print('PASS lidar analytical plane range, raw return isolation and georeferencing')

-- Invalid corrected timestamps must never select a pose or create a point.
for _,bad_time in ipairs({0/0,math.huge,-math.huge}) do
    local points=L.georeference({{id='invalid',time_s=bad_time,direction_sensor={0,0,-1},
        range_m=1.5,intensity=.4,return_number=1}},traj,mount)
    assert(#points==1 and not points[1].valid and points[1].enu_m==nil
        and points[1].reason=='outside_trajectory')
    local dropped=L.acquire('profiler_l4',traj,mount,ground,
        {{id='bad-ray',time_s=bad_time,channel=1,direction_sensor={0,0,-1}}})
    assert(#dropped==1 and dropped[1].dropped and dropped[1].range_m==nil
        and dropped[1].reason=='pose_unavailable')
end
local malformed=L.georeference({{id='missing-time',direction_sensor={0,0,-1},
    range_m=1.5,intensity=.4,return_number=1}},traj,mount)
assert(#malformed==1 and not malformed[1].valid and malformed[1].enu_m==nil)
local bad_mount=K.mount_params({0,0,1.5},{0,0,0},0,{0,0,0,1})
bad_mount.time_offset_s=0/0
local bad_offset=L.georeference(rawNadir,traj,bad_mount)
assert(#bad_offset==1 and not bad_offset[1].valid and bad_offset[1].enu_m==nil)
-- Both finite trajectory endpoints remain inclusive and the original point is unchanged.
local edges=L.georeference({{id='start',time_s=0,direction_sensor={0,0,-1},range_m=1.5},
    {id='end',time_s=2,direction_sensor={0,0,-1},range_m=1.5}},traj,mount)
assert(edges[1].valid and edges[2].valid)
near(edges[1].enu_m[1],0,1e-9);near(edges[2].enu_m[1],12,1e-9)
print('GSA_MTA_LIDAR_INVALID_TIME_PASS 5')


-- The original estimated trajectory owns strictly increasing finite poses.
-- Missing or malformed trajectories must never crash or fabricate a point.
local function pose(t, xyz, q)
    return {time_s=t,position_enu_m=xyz or {0,0,0},body_to_map_xyzw=q or {0,0,0,1}}
end
local function unavailable(trajectory)
    local ret=L.georeference(rawNadir,trajectory,mount)
    assert(#ret==1 and ret[1].valid==false and ret[1].reason=='outside_trajectory' and ret[1].enu_m==nil)
end
unavailable({})
unavailable(nil)
unavailable({pose(0),pose(1),pose(1),pose(2)})
unavailable({pose(0),pose(1.5),pose(1.2),pose(2)})
unavailable({pose(0),pose(0/0),pose(2)})
unavailable({pose(0),pose(1,{math.huge,0,0}),pose(2)})
unavailable({pose(0),pose(1,nil,{0,0,0,0}),pose(2)})
local exact_single=L.georeference(rawNadir,{pose(1,{6,0,0})},mount)
assert(exact_single[1].valid)
near(exact_single[1].enu_m[1],6,1e-9)
near(exact_single[1].enu_m[3],0,1e-9)
local dropped_no_pose=L.acquire('profiler_l4',{},mount,ground,singleRay)
assert(#dropped_no_pose==1 and dropped_no_pose[1].dropped and dropped_no_pose[1].reason=='pose_unavailable')
print('GSA_MTA_LIDAR_TRAJECTORY_BOUNDARY_PASS 9')

-- Corrupt raw observations cannot be converted into an apparently valid point.
local function raw(direction, range, id)
    return {id=id or 'bad-return',time_s=1,direction_sensor=direction,
        range_m=range,intensity=.4,return_number=1}
end
local malformed_returns={
    raw(nil,1.5),raw({0,0},1.5),raw({0,0,0},1.5),
    raw({0,0,0/0},1.5),raw({0,0,math.huge},1.5),
    raw({0,0,'bad'},1.5),raw({0,0,-1},nil),
    raw({0,0,-1},0),raw({0,0,-1},-1),
    raw({0,0,-1},0/0),raw({0,0,-1},math.huge),
    raw({0,0,-1},'bad')
}
for _,r in ipairs(malformed_returns) do
    local points=L.georeference({r},traj,mount)
    assert(#points==1 and not points[1].valid and points[1].reason=='invalid_return'
        and points[1].enu_m==nil and points[1].id==r.id)
end
local mixed=L.georeference({rawNadir[1],malformed_returns[3],
    {id='dropped',dropped=true,reason='pose_unavailable'},raw({0,0,-1},1.5,'good')},traj,mount)
assert(#mixed==4 and mixed[1].valid and not mixed[2].valid and not mixed[3].valid and mixed[4].valid)
assert(mixed[3].reason=='pose_unavailable')
for i=1,3 do near(mixed[1].enu_m[i],mixed[4].enu_m[i],1e-9) end
print('GSA_MTA_LIDAR_INVALID_RETURN_PASS 16')


-- FPS-independent scheduling: 60 Hz vs 12 Hz vs single chunk produce identical rays.
local whole = L.schedule('profiler_l4', 0, 1.0)
assert(#whole == 1000)
local function chunked(hz)
    local out = {}
    local step = 1 / hz
    for i = 0, hz - 1 do
        local sub = L.schedule('profiler_l4', i * step, (i + 1) * step)
        for _, r in ipairs(sub) do out[#out + 1] = r end
    end
    return out
end
local r60, r12 = chunked(60), chunked(12)
assert(#r60 == #whole and #r12 == #whole)
for i = 1, #whole do
    assert(r60[i].id == whole[i].id and r12[i].id == whole[i].id)
    near(r60[i].time_s, whole[i].time_s, 1e-12)
    near(r12[i].time_s, whole[i].time_s, 1e-12)
    for axis=1,3 do
        near(r60[i].direction_sensor[axis],whole[i].direction_sensor[axis],1e-12)
        near(r12[i].direction_sensor[axis],whole[i].direction_sensor[axis],1e-12)
    end
end
local multi = L.schedule('multichannel_l5', 0, 0.2)
assert(#multi == 800 and multi[1].channel == 1 and multi[8].channel == 8)
print('PASS lidar scheduler: 60 Hz, 12 Hz, 1 s chunk partitions and multichannel L5 schedule')

-- D-14 exact original L4 directions in X forward, Y left, Z up.
local fixture = arg[2] or (root .. '/../../tests/fixtures/original-l4-facade-fan.json')
local file=assert(io.open(fixture,'rb'));local fan=GSA.codec.decode(file:read('*a'));file:close()
assert(fan.decision=='D-14' and fan.source.profile_blob=='0acb59d7b0e45d95814efaa17e9dd5bcb339aa32')
local profile=L.profiles.profiler_l4
assert(profile.channels==1 and profile.lines_per_s==10 and profile.samples_per_line==100)
near(profile.max_range_m,fan.profile.range_m);near(profile.range_sigma_m,fan.profile.range_sigma_m)
local oneLine=L.schedule('profiler_l4',0,.1)
assert(#oneLine==100 and #fan.prepared_rays==6)
for i,ray in ipairs(oneLine) do
    local az=((i-1)/99-.5)*math.pi
    local expected={math.cos(-.15)*math.cos(az),math.cos(-.15)*math.sin(az),math.sin(-.15)}
    for j=1,3 do near(ray.direction_sensor[j],expected[j],1e-12) end
    near(ray.time_s,(i-1)*.001,1e-12)
end
for _,r in ipairs(fan.prepared_rays) do
    for j=1,3 do near(oneLine[r.sample_index+1].direction_sensor[j],r.direction_lidar[j],1e-12) end
end
local g=fan.sample_ground
local gv=oneLine[g.sample_index+1].direction_sensor
near(g.sensor_height_m/-gv[3],g.expected_range_m,1e-10)
near(g.sensor_height_m/-gv[3]*gv[1],g.expected_forward_m,1e-10)
local f=fan.sample_facade
local fv=oneLine[f.sample_index+1].direction_sensor
near((f.facade_y_m-f.sensor_y_m)/fv[2],f.expected_range_m,1e-10)
-- The leftmost ray sees the closer side façade; the wall behind is occluded.
local wall={{kind='box',min={0,3.5,-1.5},max={10,4.5,4.5},material='concrete'},
            {kind='box',min={0,8.5,-1.5},max={10,9.5,4.5},material='concrete'}}
local function facadePass(speed)
    local t={{time_s=0,position_enu_m={0,0,0},body_to_map_xyzw={0,0,0,1}},
             {time_s=1,position_enu_m={speed,0,0},body_to_map_xyzw={0,0,0,1}}}
    local raised=K.mount_params({0,0,2},{0,0,0},0,{0,0,0,1})
    local rows=L.georeference(L.acquire('profiler_l4',t,raised,wall,L.schedule('profiler_l4',0,.5)),t,raised)
    local first,last=math.huge,-math.huge
    local count=0
    for _,row in ipairs(rows) do
        if row.valid then
            assert(row.enu_m[2]<7.5)
            near(row.enu_m[2],3.5,1e-8)
            first=math.min(first,row.time_s);last=math.max(last,row.time_s);count=count+1
        end
    end
    assert(count>0 and last>first)
    return math.abs(speed*last-speed*first)/(last-first)/10
end
local slow,fast=facadePass(5),facadePass(15)
near(slow,.5,1e-9);near(fast,1.5,1e-9)
print('GSA_MTA_CANONICAL_L4_FACADE_FAN_PASS 100 6')


-- Faster traverse reduces support-cell density proportionally; duplicate returns do not inflate QC.
local patch = {
    {kind = 'plane', point = {0, 0, 0}, normal = {0, 0, 1}, bounds = {min = {0, -4, -1}, max = {6, 4, 1}}, material = 'concrete'}
}
local gridSpec = {origin_e = 0, origin_n = -1, cols = 6, rows = 2, cell_size_m = 1, target_density_pts_m2 = 1}
local function runPass(speed_mps)
    local duration = 6 / speed_mps
    local tr = {
        {time_s = 0, position_enu_m = {0, 0, 0}, body_to_map_xyzw = {0, 0, 0, 1}},
        {time_s = duration, position_enu_m = {6, 0, 0}, body_to_map_xyzw = {0, 0, 0, 1}}
    }
    -- Synthetic downward training sweep retained to test ground-cell density.
    -- Its original nadir geometry is intentionally NOT the production L4 fan.
    local rays = L.schedule('profiler_l4', 0, duration)
    for i,ray in ipairs(rays) do
        local theta = math.rad(-60) + ((i-1)%100)/99*math.rad(120)
        ray.direction_sensor = {math.sin(theta),0,-math.cos(theta)}
    end
    local ret = L.acquire('profiler_l4', tr, mount, patch, rays)
    return L.georeference(ret, tr, mount)
end
local slowPts = runPass(6)
local fastPts = runPass(12)
local slowGrid = L.evaluate_grid(slowPts, gridSpec)
local fastGrid = L.evaluate_grid(fastPts, gridSpec)
assert(slowGrid.distinct_points > fastGrid.distinct_points * 1.8)
-- Duplicate points with identical IDs do not inflate density.
local dupPts = {}
for _, p in ipairs(fastPts) do dupPts[#dupPts + 1] = p; dupPts[#dupPts + 1] = p end
assert(L.evaluate_grid(dupPts, gridSpec).distinct_points == fastGrid.distinct_points)
-- LOD preview decimates presentation without changing QC.
assert(#L.lod_preview(slowPts, 5) < #slowPts)
assert(L.evaluate_grid(slowPts, gridSpec).distinct_points == slowGrid.distinct_points)
print('PASS lidar speed-vs-density, duplicate ID isolation and LOD invariance')

-- Occlusion, rain 20% range reduction, pose gap drop, multi-return vegetation, and mount reprocessing.
local highMount = K.mount_params({0, 0, 45}, {0, 0, 0}, 0, {0, 0, 0, 1})
local dryHit = L.acquire('profiler_l4', traj, highMount, ground, singleRay)
local rainHit = L.acquire('profiler_l4', traj, highMount, ground, singleRay, {rain = true})
assert(#dryHit == 1 and #rainHit == 0) -- 45 m inside dry 50 m limit, outside rain 40 m limit

local gapRay = {{id = 'gap-1', time_s = 3.5, channel = 1, direction_sensor = {0, 0, -1}}}
local dropped = L.acquire('profiler_l4', traj, mount, ground, gapRay)
assert(#dropped == 1 and dropped[1].dropped and dropped[1].reason == 'pose_unavailable')

local vegGround = {
    {kind = 'box', min = {5, -1, 0.8}, max = {7, 1, 1.0}, material = 'vegetation'},
    {kind = 'plane', point = {0, 0, 0}, normal = {0, 0, 1}, material = 'asphalt'}
}
local vegMount = K.mount_params({0, 0, 3}, {0, 0, 0}, 0, {0, 0, 0, 1})
local vegRet = L.acquire('profiler_l4', traj, vegMount, vegGround, singleRay)
assert(#vegRet == 2 and vegRet[1].return_number == 1 and vegRet[2].return_number == 2)
near(vegRet[1].range_m, 2.0, 1e-6)
near(vegRet[2].range_m, 3.0, 1e-6)

-- With an injected RNG, a failed detection stays failed. The deterministic
-- no-RNG path is a separate bench mode, not a fallback after a false draw.
local function draws(values)
    local r = {uniform_calls = 0, normal_calls = 0}
    function r:uniform()
        self.uniform_calls = self.uniform_calls + 1
        return assert(values[self.uniform_calls], 'unexpected uniform draw')
    end
    function r:normal()
        self.normal_calls = self.normal_calls + 1
        return 0
    end
    return r
end
local miss = draws({0.81})
assert(#L.acquire('profiler_l4', traj, mount, ground, singleRay, {rng = miss}) == 0)
assert(miss.uniform_calls == 1 and miss.normal_calls == 0)
local edge = draws({0.80})
local edge_ret = L.acquire('profiler_l4', traj, mount, ground, singleRay, {rng = edge})
assert(#edge_ret == 1 and edge.uniform_calls == 1 and edge.normal_calls == 1)
near(edge_ret[1].range_m, 1.5, 1e-9)
local water = {{kind = 'plane', point = {0, 0, 0}, normal = {0, 0, 1}, material = 'water'}}
local water_miss = draws({0.051})
assert(#L.acquire('profiler_l4', traj, mount, water, singleRay, {rng = water_miss, noise = false}) == 0)
local water_hit = draws({0.049})
assert(#L.acquire('profiler_l4', traj, mount, water, singleRay, {rng = water_hit, noise = false}) == 1)
assert(water_miss.normal_calls == 0 and water_hit.normal_calls == 0)
-- A miss at transmitting vegetation does not stop the beam; the attenuated
-- ground return is tested separately against its own probability (0.4 * 0.8).
local through = draws({0.61, 0.31})
local through_ret = L.acquire('profiler_l4', traj, vegMount, vegGround, singleRay, {rng = through})
assert(#through_ret == 1 and through_ret[1].return_number == 2)
near(through_ret[1].range_m, 3.0, 1e-9)
assert(through.uniform_calls == 2 and through.normal_calls == 1)
local both_miss = draws({0.61, 0.33})
assert(#L.acquire('profiler_l4', traj, vegMount, vegGround, singleRay, {rng = both_miss}) == 0)
assert(both_miss.uniform_calls == 2 and both_miss.normal_calls == 0)
print('GSA_MTA_LIDAR_RNG_DETECTION_PASS 6')

-- Reprocessing same raw returns with a corrected mount updates ENU coordinates cleanly.
local badMount = K.mount_params({0.25, 0, 1.5}, {0, 0, 0}, 0, {0, 0, 0, 1})
local wrongGeo = L.georeference(rawNadir, traj, badMount)
local fixedGeo = L.georeference(rawNadir, traj, mount)
near(wrongGeo[1].enu_m[1], 6.25, 1e-9)
near(fixedGeo[1].enu_m[1], 6.00, 1e-9)
print('PASS lidar occlusion, rain range, pose gap drops, vegetation multi-return and mount reprocessing')
