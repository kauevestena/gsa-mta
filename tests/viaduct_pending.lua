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
assert(buffer:pending_snapshot()[2].rack_calibrated)
print('GSA_MTA_VIADUCT_PENDING_PASS 12 shared capacity boundaries and detached raw slices')

local third = assert(Capture.record(118,'kombi',p,0,0,true,false,pulse))
assert(#third.returns>0)
assert(select(2,B.new():lease_pending('batch-a'))=='empty')
assert(select(2,buffer:lease_pending('bad/id'))=='invalid_transfer')
local original = J.encode(buffer:pending_snapshot())
local unused = assert(buffer:lease_pending('unwritten'))
assert(unused.cancel_unwritten() and not unused.current() and not unused.cancel_unwritten())
assert(select(2,unused.release_verified())=='stale_lease')
assert(J.encode(buffer:pending_snapshot())==original)
local first = assert(buffer:lease_pending('batch-a'))
assert(first.current() and first.id=='batch-a' and first.return_count==points
    and first.slice_count==slices and first.storage_units==units)
local first_read = first.read_slice(1)
local second_read = first.read_slice(2)
assert(J.encode({first_read,second_read})==original)
assert(first.read_slice(0)==nil and first.read_slice(1.5)==nil and first.read_slice(3)==nil)
first_read.returns[1].range_m=300
second_read.viaduct_ranges.front.origin=400
first.return_count=0
first.storage_units=999
assert(J.encode({first.read_slice(1),first.read_slice(2)})==original)
assert(select(2,buffer:append(third,0,1,10,false))=='offloading')
assert(select(2,buffer:lease_pending('batch-a'))=='offloading')
assert(select(2,buffer:lease_pending('batch-b'))=='offloading')
assert(first.pause() and not first.current() and first.read_slice(1)==nil)
assert(not first.pause() and select(2,first.release_verified())=='stale_lease')
assert(select(2,buffer:append(third,0,1,10,false))=='resolve_prior_offload')
assert(select(2,buffer:lease_pending('batch-b'))=='resolve_prior_offload')
assert(J.encode(buffer:pending_snapshot())==original)
local retry = assert(buffer:lease_pending('batch-a'))
assert(retry.current() and retry.return_count==points and retry.storage_units==units and not retry.cancel_unwritten())
assert(J.encode({retry.read_slice(1),retry.read_slice(2)})==original)
assert(select(2,first.release_verified())=='stale_lease')
assert(J.encode(buffer:pending_snapshot())==original)
assert(retry.release_verified()==units and not retry.current())
local remaining, remaining_slices, remaining_units, seen_skips = buffer:counts()
assert(remaining==0 and remaining_slices==0 and remaining_units==0 and seen_skips==skips)
assert(select(2,buffer:lease_pending('empty'))=='empty')
assert(select(2,buffer:append(next_slice,points,1,10,false))=='out_of_order')
assert(buffer:append(third,points,1,10,false)==1)
local independent = assert(buffer:lease_pending('batch-b'))
assert(select(2,retry.release_verified())=='stale_lease' and independent.current())
assert(independent.read_slice(1).tick==third.tick and J.encode(independent.read_slice(1))==J.encode(buffer:pending_snapshot()[1]))
print('GSA_MTA_VIADUCT_LEASE_PASS same-batch retry and stale callbacks preserve pending slices')
