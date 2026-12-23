-- Compose the reference lease, actual async protocol and actual native store
-- through the same disposable MTA API double. The campaign callback is a
-- test acknowledgement, not a production mission registration.
local harness=dofile('tests/bus_photo_store_callbacks.lua')
for _,m in ipairs({'codec','bus_photo_buffer','bus_photo_offload','bus_photo_batch','bus_photo_async'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,B,M=GSA.codec,GSA.bus_photo_buffer,GSA.bus_photo_async
local store=assert(harness.bind('qa_buffer'))
harness.set_fault(nil)
local buffer=B.new()
assert(buffer:append({sample_id='first',sensor_id='cam_l',timestamp_s=2,
    quality_pass=false,packet={empty=J.empty_object,unknown=J.null,raw='A'}},2)==1)
assert(buffer:append({sample_id='second',sensor_id='cam_r',timestamp_s=1.5,quality_pass=true,packet={raw='B'}},1)==1)
local original={position_enu={0,0,0},anchors={{object_class='wifi_hotspot',object_id='test',position_enu={0,0,5}}},
    active_contract=true,state_after_clock='Retrabalho',protected_sample_ids={'old'},
    storage_units_used=2,remaining_autonomy_s=19,gimbalina_fled=true,gimbalina_has_fled_to_safety=true}
local function hash_bytes(bytes)return hash('sha256',bytes) end
local function transfer(lease,time)
    local state,source=lease.inputs(original,time)
    local receipt,err
    assert(M.protect(state,source,store,hash_bytes,lease.current,function(r,why)receipt=r;err=why end))
    assert(receipt==nil and buffer.count()==2)
    harness.flush()
    assert(receipt and err==nil and buffer.count()==2)
    return receipt
end
local first=assert(buffer:lease_pending('bus1'))
harness.set_fault('lost_ack')
local stored=transfer(first,40000)
assert(stored.protected_at_s==40000)
assert(select(2,first.release_verified(stored,function()return false end))=='campaign_unverified')
assert(first.pause() and buffer.count()==2)
assert(select(2,buffer:lease_pending('other'))=='resolve_prior_offload')
harness.set_fault(nil)
local retry=assert(buffer:lease_pending('bus1'))
local receipt=transfer(retry,40100)
assert(receipt.protected_at_s==40000 and receipt.sha256==stored.sha256)
assert(receipt.custody_status=='IdempotentNoOp')
local persisted=harness.payloads['qa_buffer/bus1']
assert(persisted.payload:find('"empty":{}',1,true) and persisted.payload:find('"unknown":null',1,true))
assert(retry.release_verified(receipt,function(row)
    return row.id=='bus1' and row.sha256==stored.sha256
end)==2)
assert(buffer.count()==0 and original.storage_units_used==2)
assert(receipt.transition.storage_units_used==0 and receipt.transition.remaining_autonomy_s==19)
assert(table.concat(receipt.transition.protected_sample_ids,',')=='old,first,second')
print('GSA_MTA_BUS_PHOTO_BUFFER_ASYNC_PASS')
