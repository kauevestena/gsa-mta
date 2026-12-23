-- End-to-end reference bridge against the actual server store implementation,
-- with the MTA dbQuery/dbPoll callback double; SQL is independently disk-tested.
local harness=dofile('tests/bus_photo_store_callbacks.lua')
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch','bus_photo_async'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,M=GSA.codec,GSA.bus_photo_async
local store=assert(harness.bind('qa_bridge'))
harness.set_fault(nil)
local s={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='point',position_enu={0,0,10}}},
    pending_sample_ids={'a','b'},protected_sample_ids={'old'},active_contract=true,state_after_clock='Retrabalho',
    storage_units_used=2,remaining_autonomy_s=19,gimbalina_fled=false,gimbalina_has_fled_to_safety=true}
local source={batch_id='protected-pair',contract_id='HIST-05',calendar_receipt_s=40001,pending_photos={
    {sample_id='a',sensor_id='cam_l',timestamp_s=40,quality_pass=false,packet='São Datum A'},
    {sample_id='b',sensor_id='cam_r',timestamp_s=39.5,quality_pass=true,packet='B'}}}
local snapshot=J.encode(s)
local function checksum(bytes) return hash('sha256',bytes) end
local function run(expected)
    local calls,receipt,reason=0,nil,nil
    assert(M.protect(s,source,store,checksum,function()return true end,function(r,why)
        calls=calls+1;receipt=r;reason=why
    end))
    assert(calls==0)
    harness.flush()
    assert(calls==1 and reason==expected,tostring(reason))
    assert(J.encode(s)==snapshot,'reference bridge mutated source state')
    return receipt
end
-- The actual SQLite wrapper's false command ACK occurs after its write.
-- The bridge still requires fresh exact protected row and manifest reads.
harness.set_fault('lost_ack')
local r=assert(run(nil))
assert(r.protected_at_s==40001 and r.custody_status=='Executed')
assert(r.transition.remaining_autonomy_s==19 and r.transition.storage_units_used==0)
assert(r.transition.gimbalina_fled==true and #r.transition.pending_sample_ids==0)
assert(table.concat(r.transition.protected_sample_ids,',')=='old,a,b')
harness.set_fault(nil)
source.calendar_receipt_s=40005
local retry=assert(run(nil))
assert(retry.custody_status=='IdempotentNoOp' and retry.protected_at_s==40001 and retry.sha256==r.sha256)
local stored=assert(harness.payloads['qa_bridge/protected-pair'])
assert(J.encode(J.decode(stored.payload).photos)==J.encode(source.pending_photos))
harness.manifests['qa_bridge/protected-pair'].digest='damaged'
assert(not run('read_failed'))
assert(s.storage_units_used==2)
print('GSA_MTA_BUS_PHOTO_ASYNC_STORE_PASS 3')
