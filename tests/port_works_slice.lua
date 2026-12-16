local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/science.lua')
dofile(resource .. '/core/tunnel_pose.lua')
dofile(resource .. '/core/port_works_geometry.lua')
dofile(resource .. '/core/port_works_range.lua')
dofile(resource .. '/core/tunnel_slice.lua')
dofile(resource .. '/core/port_works_slice.lua')
local J, W, T = GSA.codec, GSA.port_works_slice, GSA.tunnel_slice

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end
local function copy(value) return J.decode(J.encode(value)) end

local suite, truth = read(inputs), read(expected)
assert(suite.suite == 'hist-10-works-range/0.1.0' and truth.suite == suite.suite)
local cases, saved = 0, nil
for _, case in ipairs(suite.cases) do
    local oracle = truth.cases[case.id]
    local record = {
        tick=case.tick, time_s=case.tick/60, profile_id='lidar-bench', rack_calibrated=true,
        worksite_ranges=oracle.observation, mount={lever_arm_body_m={0.27,-0.18,0.92},
            sensor_to_body_xyzw={0,math.sqrt(0.5),0,math.sqrt(0.5)},time_offset_s=0},
        returns={{range_m=6,azimuth_rad=0.31,elevation_rad=-0.27,intensity=0.625,number=1,total=2,rain=false},
                 {range_m=9,azimuth_rad=0.31,elevation_rad=-0.27,intensity=0.25,number=2,total=2,rain=true}}}
    local unmodified = J.encode(record)
    local ok, projected = pcall(W.reconstruct, record)
    assert(unmodified==J.encode(record))
    if oracle.solve == J.null then
        assert(not ok and string.find(projected,'outside worksite lane',1,true))
    else
        assert(ok and projected.rack_calibrated and projected.ranges_corridor==suite.area_id)
        assert(projected.zupt_portal==nil and projected.tunnel_ranges==nil and projected.tick==record.tick)
        assert(#projected.samples==#record.returns)
        local h, center = oracle.solve.heading_rad, oracle.solve.position_enu_m
        local c, s = math.cos(h), math.sin(h)
        for i, raw in ipairs(record.returns) do
            -- Independently compose a 90-degree mount pitch and the published yaw.
            local x = raw.range_m * math.cos(raw.elevation_rad) * math.cos(raw.azimuth_rad)
            local y = raw.range_m * math.cos(raw.elevation_rad) * math.sin(raw.azimuth_rad)
            local z = raw.range_m * math.sin(raw.elevation_rad)
            local a,b = z+0.27,y-0.18
            local p = projected.samples[i]
            assert(math.abs(p.east-(center[1]+c*a-s*b)) < 1e-7)
            assert(math.abs(p.north-(center[2]+s*a+c*b)) < 1e-7)
            assert(math.abs(p.up-(center[3]+0.92-x)) < 1e-7)
            assert(p.id==record.tick*1024+i-1 and p.time_s==record.time_s)
            assert(p.intensity==raw.intensity and p.number==raw.number and p.rain==raw.rain)
        end
        local altered = copy(record)
        altered.pose = {position_enu_m={1,2,3}, body_to_map_xyzw={0,0,0,1}}
        altered.truth_position = {0,0,0}
        assert(J.encode(W.reconstruct(altered)) == J.encode(projected))
        saved = record
    end
    cases = cases + 1
end
assert(cases==6 and saved)
for _, edit in ipairs({
    function(r) r.rack_calibrated=false end,
    function(r) r.time_s=r.time_s+0.01 end,
    function(r) r.mount.time_offset_s=0.01 end,
    function(r) r.worksite_ranges.zupt_portal=0 end,
    function(r) r.worksite_ranges.corridor=nil end,
    function(r) r.returns[1].range_m=0 end,
    function(r) r.returns={} end,
    function(r) r.worksite_ranges=nil end,
}) do
    local bad = copy(saved)
    edit(bad)
    assert(not pcall(W.reconstruct,bad))
end
local foreign = copy(saved); foreign.tunnel_ranges = foreign.worksite_ranges
assert(not pcall(T.reconstruct,foreign))
print('GSA_MTA_PORT_WORKS_SLICE_PASS calibrated worksite ranges and polar returns')
