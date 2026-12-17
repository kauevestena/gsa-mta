local resource, expected = assert(arg[1]), assert(arg[2])
for _, path in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_lidar_slice'}) do
    dofile(resource..'/core/'..path..'.lua')
end
local V, J = GSA.viaduct_lidar_slice, GSA.codec
local f = assert(io.open(expected, 'rb'))
local fixture = J.decode(f:read('*a'))
assert(f:close())
assert(fixture.suite == 'hist-07-viaduct-range/0.1.0')
local source = fixture.capture_cases['second-half-tie-even']
local function antenna(v) return {origin=v[1],east=v[2],north=v[3],up=v[4]} end
local function slice(tick)
    return {tick=tick,time_s=tick/60,profile_id='lidar-bench',rack_calibrated=true,
        pose={position_enu_m={900000,10,-900}}, -- Irrelevant stale cached estimate.
        viaduct_ranges={corridor='port_viaduct',station=source.observation.station,
            front=antenna(source.observation.front_m),rear=antenna(source.observation.rear_m)},
        mount={lever_arm_body_m={.2,-.1,2},sensor_to_body_xyzw={0,math.sin(-math.pi/4),0,math.cos(-math.pi/4)},time_offset_s=0},
        returns={{azimuth_rad=0,elevation_rad=0,range_m=3.6,intensity=.4,total=2,number=1,rain=false},
            {azimuth_rad=math.pi/2,elevation_rad=0,range_m=4.1,intensity=.2,total=2,number=2,rain=true}}}
end

local record = slice(121)
local before = J.encode(record)
local result = V.reconstruct(record)
assert(J.encode(record) == before , 'changed recorded evidence')
record.pose.position_enu_m = {-40000,25,500}
assert(J.encode(result) == J.encode(V.reconstruct(record)), 'trusted the stored pose rather than ranges')
assert(result.tick == 121 and #result.samples == 2)
local xyz, yaw = source.solved.position_enu_m, source.solved.heading_rad
-- The first two rays are sensor +X and +Y. With -90° around body Y,
-- they become body +Z and +Y; apply the saved lever then recovered yaw.
local target1 = {xyz[1]+.2*math.cos(yaw)+.1*math.sin(yaw),
    xyz[2]+.2*math.sin(yaw)-.1*math.cos(yaw), xyz[3]+5.6}
local target2 = {xyz[1]+.2*math.cos(yaw)-4*math.sin(yaw),
    xyz[2]+.2*math.sin(yaw)+4*math.cos(yaw), xyz[3]+2}
for i, want in ipairs({target1,target2}) do
    local row = result.samples[i]
    assert(math.abs(row.east-want[1]) < 1e-7 and math.abs(row.north-want[2]) < 1e-7
        and math.abs(row.up-want[3]) < 1e-7)
    assert(row.id == 121*1024+i-1 and row.time_s == 121/60 and row.number == i)
    assert(row.intensity == record.returns[i].intensity and row.spurious_rain == (i == 2))
end

local early, late, same_tick = slice(120), slice(123), slice(123)
same_tick.returns[1].intensity = .125
local skipped_rack, skipped_corridor = slice(119), slice(122)
skipped_rack.rack_calibrated = false
skipped_corridor.viaduct_ranges.corridor = 'port_tunnel'
local batches = {{id='first',slices={late,skipped_rack}}, {id='second',slices={skipped_corridor,early,same_tick}}}
local replay = assert(V.replay_already_protected_batches(batches))
assert(J.encode(replay.batch_ids) == '["first","second"]' and #replay.samples == 6)
assert(replay.samples[1].id == 120*1024 and replay.samples[3].id == 123*1024
    and replay.samples[3].intensity == .4 and replay.samples[5].intensity == .125)
assert(#assert(V.replay_already_protected_batches({})).samples == 0)
local invalid = slice(124)
invalid.mount.time_offset_s = .01
assert(not pcall(V.reconstruct, invalid))
assert(not V.replay_already_protected_batches({{id='bad',slices={invalid}}}))
invalid = slice(124)
invalid.returns[1].range_m = 0
assert(not pcall(V.reconstruct, invalid))
print('GSA_MTA_VIADUCT_SLICE_REPLAY_PASS measured points, mount and protected-list filter')
