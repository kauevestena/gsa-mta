local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
for _, path in ipairs({'codec','tunnel_pose','viaduct_field_range'}) do dofile(resource..'/core/'..path..'.lua') end
local J, V = GSA.codec, GSA.viaduct_field_range
local function read(file_name)
    local file = assert(io.open(file_name, 'rb'))
    local data = J.decode(file:read('*a'))
    assert(file:close())
    return data
end
local data, want = read(inputs), read(expected)
assert(data.suite == 'hist-07-viaduct-range/0.1.0' and want.suite == data.suite)
assert(#data.lane_witnesses == 12 and #data.capture_cases == 5 and #data.rejection_cases == 5)
for i, position in ipairs(data.lane_witnesses) do
    assert(V.in_recording_lane(position) == want.lane_pass[i])
    assert((V.capture(position,0,1) ~= nil) == want.lane_pass[i])
end
local keys = {'origin','east','north','up'}
local function antenna(raw)
    local result = {}
    for i, key in ipairs(keys) do result[key] = raw[i] end
    return result
end
local function record(raw)
    local stop = raw.stationary_portal
    if stop == J.null then stop = nil end
    return {station=raw.station,corridor=raw.corridor,zupt_portal=stop,front=antenna(raw.front_m),rear=antenna(raw.rear_m)}
end
for _, case in ipairs(data.capture_cases) do
    local reference = assert(want.capture_cases[case.id])
    local raw = record(reference.observation)
    local capture = assert(V.capture(case.position_enu_m,case.heading_rad,case.tick),case.id)
    assert(capture.station == raw.station and capture.corridor == raw.corridor and capture.zupt_portal == nil)
    assert(capture.position_enu_m == nil and capture.heading_rad == nil)
    for _, side in ipairs({'front','rear'}) do
        for _, field in ipairs(keys) do assert(math.abs(capture[side][field]-raw[side][field]) < 2e-9,case.id) end
    end
    local before = J.encode(raw)
    local pose = V.solve(raw,case.tick/60)
    assert(J.encode(raw) == before and pose.time_s == case.tick/60)
    assert(math.abs(pose.heading_rad-reference.solved.heading_rad) < 5e-8,case.id)
    for i=1,3 do assert(math.abs(pose.position_enu_m[i]-reference.solved.position_enu_m[i]) < 5e-8,case.id) end
    assert(not pcall(GSA.tunnel_pose.solve,raw,case.tick/60), 'viaduct ranges cannot become a tunnel fix or stop')
end
for _, case in ipairs(data.rejection_cases) do
    local ok, reason = pcall(V.solve,record(case.observation),0)
    assert(not ok and tostring(reason):find(want.rejection_reason[case.id],1,true),case.id)
end
print('GSA_MTA_VIADUCT_FIELD_RANGE_PASS 12 lane, 5 pose and 5 rejected records')
