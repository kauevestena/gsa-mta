local source=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
    'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
    'rain_capture','rain_pending_buffer'}) do dofile(source..'/core/'..name..'.lua') end
local B,J=GSA.rain_pending_buffer,GSA.codec
local buffer=B.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
    rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
    rack_needs_calibration=false}
local resources={protected_returns=0,free_units=1,remaining_autonomy_s=10,gimbalina_fled=false,
    pending_returns=999,pending_slices=9}
local function counts(n,s,u,k)
    local a,b,c,d=buffer.counts()
    assert(a==n and b==s and c==u and d==k,table.concat({a,b,c,d},','))
end
local function sample(n)
    local calls=0
    return function()
        calls=calls+1
        if calls<=n then return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}} end
        return {}
    end
end
local function capture(t,n)
    return buffer:capture(t,field,.2,0,resources,sample(n))
end
local function no_sample()error('should not sample')end
counts(0,0,0,0)
local prior=J.encode({field,resources})
assert(capture(1,100)==1);counts(100,1,1,0)
assert(J.encode({field,resources})==prior)
resources.free_units=0
assert(capture(2,100)==0);counts(200,2,1,0)
assert(select(2,buffer:capture(2,field,.2,0,resources,no_sample))=='out_of_order')
assert(select(2,capture(3,0))=='empty');counts(200,2,1,0)
field.rain=false
assert(select(2,buffer:capture(3,field,.2,0,resources,no_sample))=='field_gate')
field.rain=true
field.rack_needs_calibration=true
assert(capture(3,100)==0);counts(300,3,1,0)
assert(buffer.snapshot()[3].rack_needs_calibration)
-- Reentrant callback cannot append or take an offload lease.
assert(buffer:capture(4,field,.2,0,resources,function()
    assert(select(2,buffer:capture(5,field,.2,0,resources,no_sample))=='offloading_or_sampling')
    assert(select(2,buffer:lease_pending('inside'))=='offloading_or_sampling')
    return {}
end)==nil)
counts(300,3,1,0)
for i=4,10 do assert(capture(i,100)==0)end
counts(1000,10,1,0)
assert(select(2,capture(11,1))=='capacity');counts(1000,10,1,1)
-- In-memory snapshots and lease reads cannot mutate the owned rows.
local stored=J.encode(buffer.snapshot())
local copy=buffer.snapshot();copy[1].recorded.returns[1].range_m=0
assert(J.encode(buffer.snapshot())==stored)
local lease=assert(buffer:lease_pending('rain-upload-1'))
assert(lease.storage_units==1 and lease.return_count==1000 and lease.slice_count==10)
assert(lease.read_slice(1));lease.read_slice(1).recorded.rain_ranges.front.origin=0
assert(J.encode(buffer.snapshot())==stored)
assert(select(2,buffer:capture(11,field,.2,0,resources,no_sample))=='offloading_or_sampling')
assert(lease.cancel_unwritten() and not lease.current())
local first=assert(buffer:lease_pending('rain-upload-1'))
assert(first.pause() and not first.current())
assert(select(2,capture(11,1))=='resolve_prior_offload')
assert(select(2,buffer:lease_pending('other'))=='resolve_prior_offload')
local retry=assert(buffer:lease_pending('rain-upload-1'))
assert(not retry.cancel_unwritten() and retry.current())
assert(J.encode(buffer.snapshot())==stored)
assert(select(2,first.release_verified())=='stale_lease')
assert(retry.release_verified()==1 and not retry.current())
counts(0,0,0,1)
assert(not retry.release_verified())
resources.free_units=1
assert(select(2,capture(10,1))=='out_of_order')
assert(capture(11,1)==1);counts(1,1,1,1)
-- A distinct lane can own a separate buffer, never another player's rows.
local independent=B.new();assert(independent.counts()==0)
print('GSA_MTA_RAIN_PENDING_BUFFER_PASS 10')
