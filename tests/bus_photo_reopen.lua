GSA={}
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch','bus_photo_recovery'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,M=GSA.codec,GSA.bus_photo_recovery
-- Preserve the codec's existing default behavior and opt into exact
-- empty-object preservation only for this canonical custody decode.
assert(J.encode(J.decode('{}'))=='[]')
assert(J.encode(J.decode('{"a":{},"b":[],"c":null}',true))=='{"a":{},"b":[],"c":null}')
local function hash(bytes)
    local n=11
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',n)
end
local source={batch_id='prepared',contract_id='HIST-05',calendar_receipt_s=42000,
    pending_photos={{sample_id='a',sensor_id='front',timestamp_s=1,quality_pass=false,packet={empty=J.empty_object,unknown=J.null}},
        {sample_id='b',sensor_id='right',timestamp_s=2,quality_pass=true,packet='São Datum'}}}
local state={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='point',position_enu={0,0,0}}},
    active_contract=true,state_after_clock='Coletando',pending_sample_ids={'a','b'},protected_sample_ids={},
    storage_units_used=2,remaining_autonomy_s=19,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
local prepared=assert(GSA.bus_photo_batch.prepare(state,source))
local row={id=prepared.id,contract=prepared.contract,stage='offloading',bytes=prepared.bytes,
    sha256=hash(prepared.bytes),saved_at_s=42000}
local buffer=assert(M.reopen_prepared(row,nil,hash))
assert(buffer.stage=='Buffered' and buffer.resume_same_id and not buffer.requires_reconciliation)
assert(J.encode(buffer.photos)==J.encode(source.pending_photos))
source.pending_photos=buffer.photos;source.calendar_receipt_s=42005
assert(GSA.bus_photo_batch.prepare(state,source).bytes==row.bytes)
local manifest={id=row.id,contract=row.contract,sha256=row.sha256,committed_at_s=42002}
local reopened=assert(M.reopen_prepared(row,manifest,hash))
assert(reopened.stage=='Protected' and reopened.protected_at_s==42002 and not reopened.resume_same_id)
row.stage,row.saved_at_s='protected',42002
assert(M.reopen_prepared(row,manifest,hash).protected_at_s==42002)
manifest.sha256=string.rep('f',64)
local disputed=assert(M.reopen_prepared(row,manifest,hash))
assert(disputed.stage=='Buffered' and disputed.requires_reconciliation)
row.bytes=row.bytes..' '
assert(select(2,M.reopen_prepared(row,manifest,hash))=='corrupt_payload')
row.bytes=prepared.bytes
local malformed=J.decode(row.bytes,true);malformed.metadata.storage_units=99
row.bytes=J.encode(malformed);row.sha256=hash(row.bytes)
assert(select(2,M.reopen_prepared(row,nil,hash))=='metadata_mismatch')
print('GSA_MTA_BUS_PHOTO_REOPEN_PASS 6')
