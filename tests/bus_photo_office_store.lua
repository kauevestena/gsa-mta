local harness=dofile('tests/bus_photo_store_callbacks.lua')
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch','bus_photo_recovery','bus_photo_office_selection'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,B,M=GSA.codec,GSA.bus_photo_batch,GSA.bus_photo_office_selection
local store=assert(harness.bind('qa_office'))
harness.set_fault(nil)
local function checksum(bytes)return hash('sha256',bytes) end
local function call(method,...)
    local ok,result,calls=nil,nil,0
    local a={...};a[#a+1]=function(good,value) calls=calls+1;ok,result=good,value end
    local unpack_values=table.unpack or unpack
    method(unpack_values(a)); harness.flush()
    assert(calls==1 and ok)
    return result
end
local function prepare(id,photo,time)
    local state={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='point',position_enu={0,0,0}}},
        pending_sample_ids={photo.sample_id},protected_sample_ids={},state_after_clock='Coletando',
        active_contract=true,storage_units_used=1,remaining_autonomy_s=5,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
    local source={batch_id=id,contract_id='HIST-05',calendar_receipt_s=time,pending_photos={photo}}
    local p=assert(B.prepare(state,source))
    local sha=checksum(p.bytes)
    call(store.stage,{id=id,contract='HIST-05',stage='offloading',bytes=p.bytes,sha256=sha,saved_at_s=time})
    return p,sha
end
local a,sa=prepare('a',{sample_id='failed',sensor_id='left',timestamp_s=20,quality_pass=false},5)
local b,sb=prepare('b',{sample_id='passed',sensor_id='front',timestamp_s=19,quality_pass=true},3)
prepare('pending',{sample_id='pending-valid',sensor_id='right',timestamp_s=21,quality_pass=true},1)
-- Commit in the opposite order from original registration time.
call(store.commit,'a',a.bytes,sa,8,function() return true end)
call(store.commit,'b',b.bytes,sb,10,function() return true end)
local function inspected(id)return {row=call(store.read,id),manifest=call(store.read_manifest,id)} end
local observed={inspected('a'),inspected('b'),inspected('pending')}
assert(observed[1].row.registered_at_s==5 and observed[1].row.saved_at_s==8)
assert(observed[2].row.registered_at_s==3 and observed[2].row.saved_at_s==10)
local full=assert(M.from_prepared(observed,{'a','b','pending'},false,checksum))
assert(table.concat(full.batch_ids,',')=='b,a' and table.concat(full.selected_sample_ids,',')=='passed,failed')
local pruned=assert(M.from_prepared(observed,{'a','b','pending'},true,checksum))
assert(table.concat(pruned.selected_sample_ids,',')=='passed')
local excluded=assert(M.from_prepared(observed,{'a'},true,checksum))
assert(table.concat(excluded.selected_sample_ids,',')=='failed')
observed[1].manifest.sha256=string.rep('f',64)
assert(select(2,M.from_prepared(observed,{'a','b'},true,checksum))=='invalid_protected_artifact')
print('GSA_MTA_BUS_OFFICE_PROTECTED_SELECTION_PASS 4')
