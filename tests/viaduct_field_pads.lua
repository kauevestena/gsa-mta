local root, inputs_path, expected_path = assert(arg[1]), assert(arg[2]), assert(arg[3])
for _, module in ipairs({'codec','tunnel_pose','viaduct_field_range'}) do
    dofile(root..'/core/'..module..'.lua')
end
local J, V = GSA.codec, GSA.viaduct_field_range
local function read(path)
    local file = assert(io.open(path,'rb'))
    local data = J.decode(file:read('*a'))
    assert(file:close())
    return data
end
local input, expected = read(inputs_path), read(expected_path)
assert(input.suite == 'hist-07-viaduct-pads/0.1.0' and input.suite == expected.suite)
local count = 0
for label, position in pairs(input.cases) do
    local pad = V.field_pad_at(position)
    assert((pad or J.null) == expected.eligible_pad[label], label)
    count = count+1
end
assert(count == 11)
assert(not V.field_pad_at({500620, 7401200}) and not V.field_pad_at({0/0, 7401200, 100}))
assert(V.in_recording_lane(input.cases.east_in_lane_not_pad))
assert(not V.in_recording_lane(input.cases.east_outside_lane_still_pad))
local record = assert(V.capture(input.cases.west_center, 0, 1))
assert(record.zupt_portal == nil and record.corridor == 'port_viaduct')
print('GSA_MTA_VIADUCT_FIELD_PAD_PASS 11 shared three-dimensional field witnesses')
