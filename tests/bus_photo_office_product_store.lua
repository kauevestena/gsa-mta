local harness=dofile('tests/bus_photo_store_callbacks.lua')
for _,m in ipairs({'codec','bus_photo_offload','bus_photo_batch','bus_photo_recovery',
    'bus_photo_office_selection','bus_photo_office_product'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,B,M=GSA.codec,GSA.bus_photo_batch,GSA.bus_photo_office_product
local store=assert(harness.bind('qa_product'))
harness.set_fault(nil)
local function checksum(bytes)return hash('sha256',bytes) end
local function call(method,...)
    local ok,result,calls=nil,nil,0
    local a={...};a[#a+1]=function(good,value) calls=calls+1;ok,result=good,value end
    local unpack_values=table.unpack or unpack
    method(unpack_values(a));harness.flush()
    assert(calls==1 and ok)
    return result
end
local function protect(id,photo,registered,committed)
    local state={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='point',position_enu={0,0,0}}},
        pending_sample_ids={photo.sample_id},protected_sample_ids={},state_after_clock='Coletando',
        active_contract=true,storage_units_used=1,remaining_autonomy_s=5,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
    local p=assert(B.prepare(state,{batch_id=id,contract_id='HIST-05',calendar_receipt_s=registered,pending_photos={photo}}))
    local sha=checksum(p.bytes)
    call(store.stage,{id=id,contract='HIST-05',stage='offloading',bytes=p.bytes,sha256=sha,saved_at_s=registered})
    call(store.commit,id,p.bytes,sha,committed,function() return true end)
end
local function photo(id,stamp,passed,features,masks)
    return {sample_id=id,sensor_id='camera-360-front',timestamp_s=stamp,quality_pass=passed,
        observed_features=features,privacy_masks=masks}
end
protect('A',photo('a',30,true,{{target_id='face-a',requires_privacy_review=true}},{{target_id='plate-a'}}),40,60)
protect('B',photo('b',10,true,{},{}),50,70)
protect('C',photo('c',20,false,{{target_id='face-c',requires_privacy_review=true}},{}),55,75)
protect('missing',photo('missing',25,true,nil,{}),56,76)
local function read(id)return {row=call(store.read,id),manifest=call(store.read_manifest,id)} end
local rows={read('B'),read('C'),read('A'),read('missing')}
local got=assert(M.from_prepared(rows,{'A','B','C'},false,'Technical',true,checksum))
assert(table.concat(got.batch_ids,',')=='A,B,C')
assert(table.concat(got.selected_sample_ids,',')=='a,b,c')
assert(J.encode(got.product_samples)=='[{"batch_id":"B","sample_id":"b"},{"batch_id":"C","sample_id":"c"},{"batch_id":"A","sample_id":"a"}]')
assert(J.encode(got.confirmed_masks_by_sample_id)=='{"a":["face-a","plate-a"],"b":[],"c":["face-c"]}')
local pruned=assert(M.from_prepared(rows,{'A','B','C'},true,'Technical',true,checksum))
assert(#pruned.product_samples==2 and pruned.product_samples[1].batch_id=='B' and #pruned.confirmed_masks_by_sample_id.c==1)
assert(select(2,M.from_prepared(rows,{'missing'},false,'Technical',true,checksum))=='missing_privacy_evidence')
rows[1].manifest.sha256=string.rep('f',64)
assert(select(2,M.from_prepared(rows,{'A','B','C'},false,'Arcade',false,checksum))=='invalid_protected_artifact')
print('GSA_MTA_BUS_OFFICE_PRODUCT_STORE_PASS 4')
