local root, inputs_path, expected_path = assert(arg[1]), assert(arg[2]), assert(arg[3])
for _, module in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns','viaduct_pending'}) do
    dofile(root..'/core/'..module..'.lua')
end
local J, B, Capture, Returns = GSA.codec, GSA.viaduct_pending, GSA.viaduct_capture, GSA.viaduct_returns
local function read(path)
    local file = assert(io.open(path,'rb'))
    local parsed = J.decode(file:read('*a'))
    assert(file:close())
    return parsed
end
local inputs, expected = read(inputs_path), read(expected_path)
assert(inputs.suite == 'hist-07-viaduct-buffer/0.1.0' and expected.suite == inputs.suite)
local cases = 0
local unpack_values = table.unpack or unpack
for id, row in pairs(inputs.cases) do
    local charge, reason = B.admit(unpack_values(row))
    local result = charge ~= nil and {'append',row[1]+row[4],row[2]+1,charge,0}
        or {reason,row[1],row[2],0,reason=='capacity' and 1 or 0}
    assert(J.encode(result)==J.encode(expected.cases[id]),id)
    cases = cases+1
end
assert(cases==12)

-- The pending path receives actual opaque-detector measurements.
local buffer, pulse = B.new(), Returns.sampler()
local p = {500680,7401200,100}
local s = assert(Capture.record(116,'kombi',p,0,0,false,false,pulse))
local next_slice = assert(Capture.record(117,'kombi',p,0,0,true,false,pulse))
assert(#s.returns+#next_slice.returns<1000)
s.truth_enu=p
s.mount.truth_up=100
s.viaduct_ranges.front.truth_range=10
assert(buffer:append(s,0,1,10,false)==1)
local frozen = buffer:pending_snapshot()
assert(not frozen[1].rack_calibrated and frozen[1].truth_enu==nil
    and frozen[1].mount.truth_up==nil and frozen[1].viaduct_ranges.front.truth_range==nil)
assert(frozen[1].returns[1].range_m==s.returns[1].range_m)
s.returns[1].range_m=100
frozen[1].returns[1].range_m=200
assert(buffer:pending_snapshot()[1].returns[1].range_m~=100
    and buffer:pending_snapshot()[1].returns[1].range_m~=200)
assert(select(2,buffer:append({returns={}},0,0,0,false))=='empty')
assert(select(2,buffer:append(s,0,0,10,false))=='out_of_order')
assert(select(2,buffer:append(next_slice,0,0,0,false))=='capacity')
assert(buffer:append(next_slice,0,0,10,false)==0)
local points,slices,units,skips = buffer:counts()
assert(points==#s.returns+#next_slice.returns and slices==2 and units==1 and skips==1)
assert(buffer:pending_snapshot()[2].rack_calibrated and buffer.lease_pending==nil)
print('GSA_MTA_VIADUCT_PENDING_PASS 12 shared capacity boundaries and detached raw slices')
