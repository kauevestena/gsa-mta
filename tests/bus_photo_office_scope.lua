local harness=dofile('tests/bus_photo_store_callbacks.lua')
for _,m in ipairs({'codec','bus_lane','bus_inventory','bus_photo_offload','bus_photo_batch','bus_photo_recovery',
    'bus_photo_office_selection','bus_photo_office_product','bus_photo_office_scope'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,B,M=GSA.codec,GSA.bus_photo_batch,GSA.bus_photo_office_scope
local store=assert(harness.bind('qa_scope'));harness.set_fault(nil)
local function checksum(bytes)return hash('sha256',bytes) end
local function call(method,...)
    local ok,result,calls=nil,nil,0
    local a={...};a[#a+1]=function(good,value)calls=calls+1;ok,result=good,value end
    local unpack_values=table.unpack or unpack
    method(unpack_values(a));harness.flush();assert(calls==1 and ok);return result
end
local function protect(id,photos,registered,committed)
    local ids={};for _,p in ipairs(photos) do ids[#ids+1]=p.sample_id end
    local state={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='point',position_enu={0,0,0}}},
        pending_sample_ids=ids,protected_sample_ids={},state_after_clock='Coletando',active_contract=true,
        storage_units_used=#ids,remaining_autonomy_s=5,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
    local p=assert(B.prepare(state,{batch_id=id,contract_id='HIST-05',calendar_receipt_s=registered,pending_photos=photos}))
    local sha=checksum(p.bytes)
    call(store.stage,{id=id,contract='HIST-05',stage='offloading',bytes=p.bytes,sha256=sha,saved_at_s=registered})
    call(store.commit,id,p.bytes,sha,committed,function()return true end)
end
local target='bus_stop_port_01'
local function photo(id,time,passed,sensor,feature)
    return {sample_id=id,sensor_id=sensor or 'camera-360-front',timestamp_s=86400+time,
        quality_pass=passed,observed_features={{target_id=feature or target,requires_privacy_review=false}},
        privacy_masks={}}
end
local photos={}
for i=1,9 do photos[#photos+1]=photo('pass-'..i,i==1 and 36000 or (i==9 and 57599 or 43000+i),true) end
photos[#photos+1]=photo('fail-1',43000,false)
photos[#photos+1]=photo('before',35999,true)
photos[#photos+1]=photo('after',57600,true)
photos[#photos+1]=photo('other-sensor',43000,true,'camera-front')
photos[#photos+1]=photo('other-target',43000,true,nil,'unrelated')
protect('A',photos,150000,150005)
protect('B',{photo('fail-2',43100,false)},150006,150010)
-- Deliberately repeated prepared ID: queue picks earlier acquisition
-- (outside the window), even though it was registered later.
protect('D',{photo('pass-1',35998,false)},150011,150012)
local function read(id)return {row=call(store.read,id),manifest=call(store.read_manifest,id)} end
local rows={read('B'),read('A'),read('D')}
local first=assert(M.from_prepared(rows,{'A'},false,'Technical',false,checksum))
assert(first.source=='protected_reference_records' and #first.full_selected_sweep_ids==14)
assert(#first.fraction_face_ids==10 and first.valid_face_count==9 and first.valid_image_fraction_passed)
assert(math.abs(first.valid_image_fraction-.9)<1e-12)
local second=assert(M.from_prepared(rows,{'A','B'},false,'Technical',false,checksum))
assert(#second.full_selected_sweep_ids==15 and #second.fraction_face_ids==11 and second.valid_face_count==9)
assert(not second.valid_image_fraction_passed and math.abs(second.valid_image_fraction-9/11)<1e-12)
local pruned=assert(M.from_prepared(rows,{'A','B'},true,'Arcade',true,checksum))
assert(#pruned.full_selected_sweep_ids==13 and #pruned.fraction_face_ids==9 and pruned.valid_image_fraction==1)
assert(pruned.privacy_redacted==nil and pruned.intermediate_inventory_passed==nil and pruned.format_valid==nil)
local duplicate=assert(M.from_prepared(rows,{'A','D'},true,'Technical',true,checksum))
assert(#duplicate.full_selected_sweep_ids==13 and #duplicate.fraction_face_ids==8 and duplicate.valid_face_count==8)
for _,id in ipairs(duplicate.fraction_face_ids) do assert(id~='pass-1') end
assert(select(2,M.from_prepared(rows,{},false,'Technical',false,checksum))=='upload_first')
rows[1].manifest.sha256=string.rep('f',64)
assert(select(2,M.from_prepared(rows,{'A','B'},false,'Technical',false,checksum))=='invalid_protected_artifact')
print('GSA_MTA_BUS_OFFICE_PROTECTED_SCOPE_PASS 6')
