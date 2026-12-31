local r=assert(arg[1])
-- Load the actual resource dependency order, not a test-only order.
local f=assert(io.open(r..'/meta.xml','rb'))
local xml=f:read('*a');f:close()
local wanted={codec=true, bus_lane=true, bus_inventory=true, authorized_thumbnail=true, bus_photo_office_selection=true, bus_photo_office_product=true, bus_photo_privacy=true, bus_photo_privacy_product=true}
for name in xml:gmatch('src="core/([%w_]+)%.lua"') do
 if wanted[name] then dofile(r..'/core/'..name..'.lua');wanted[name]=nil end
end
assert(next(wanted)==nil)
local J,M=GSA.codec,GSA.bus_photo_privacy_product
local function hash(s)
 local v=0;for i=1,#s do v=(v*31+s:byte(i))%2147483647 end
 return string.rep(string.format('%08x',v),8)
end
local function photo(id,quality,feature,masks)
 return {sample_id=id,quality_pass=quality,observed_features=feature and {{target_id=feature,requires_privacy_review=true,bounds_px={4,5,30,40}}} or {},
 privacy_masks=masks or {},camera_packet={intrinsics={width=512,height=512},
 thumbnail={width=256,height=144,format='rgb8',full_texture_persisted=false},thumbnail_rgb_base64=string.rep('////',256*144)}}
end
local function batch(id,registered,start,photos)
 return {batch_id=id,registered_at_s=registered,start_time_s=start,stage='Protected',contract_id='HIST-05',
 manifest_member=true,machine_protected=true,samples=photos}
end
-- Registration decides confirmations, acquisition start decides first source.
-- Duplicate sample 'a' has distinct targets in the two records.
local source={contract_id='HIST-05',prune_rejected=false,mode='Technical',privacy_masks_applied=true,
 artifacts={batch('late-source',10,30,{photo('a',true,'confirmed-first')}),
 batch('early-source',20,10,{photo('a',true,'different-product-target'),photo('b',false,'pruned-face')}),
 batch('third',30,20,{photo('c',true,nil,{{target_id='already',applied=true,bounds_px={1,2,3,4}}})})}}
local function run(revoke)
 local q,out,ticks={},{},0
 M.start(source,hash,function(fn)q[#q+1]=fn;assert(#q==1)end,
 function()return not revoke or ticks<2 end,
 function(ok,result)assert(#out==0);out={ok,result}end)
 while #q>0 do local fn=table.remove(q,1);ticks=ticks+1;fn();assert(ticks<50)end
 assert(#out==2)
 return out,ticks
end
source.artifacts[#source.artifacts+1]={batch_id='ineligible',registered_at_s=1,stage='Buffered',contract_id='HIST-05',manifest_member=false,machine_protected=false,samples={false}}
local before=J.encode(source)
local a,n=run()
assert(a[1] and n==4 and not a[2].privacy.privacy_compliant)
assert(a[2].privacy.total_sensitive_regions==3 and a[2].privacy.applied_mask_count==2)
assert(J.encode(a[2].privacy.pending_unmasked_target_ids)=='["a:different-product-target"]')
assert(a[2].product.product_samples[1].batch_id=='early-source')
assert(a[2].privacy.before_thumbnail_sha256_by_sample_id.b~=a[2].privacy.after_thumbnail_sha256_by_sample_id.b)
assert(J.encode(source)==before)
source.prune_rejected=true
local b=run()
assert(b[1] and #b[2].product.product_samples==2 and b[2].privacy.total_sensitive_regions==2)
assert(b[2].privacy.before_thumbnail_sha256_by_sample_id.b==nil)
source.prune_rejected=false
source.mode='Arcade'
local c=run();assert(c[1] and c[2].privacy.privacy_compliant and c[2].privacy.applied_mask_count==3)
source.mode='Technical';source.privacy_masks_applied=false
local d=run();assert(d[1] and d[2].privacy.applied_mask_count==1 and #d[2].privacy.pending_unmasked_target_ids==2)
local stale=run(true);assert(not stale[1] and stale[2]=='privacy_selection_changed')
source.artifacts[2].samples[1].camera_packet.thumbnail_rgb_base64='broken'
local broken=run();assert(not broken[1] and broken[2]=='invalid_privacy_thumbnail')
-- Reuse the original 9/10 eligible stop-face scope. A sensitive feature
-- on a different selected face must still block Technical privacy.
local fixture=GSA.bus_inventory.intermediate_scope_examples()
local fixture_ids,fixture_photos={},{}
for _,id in ipairs(fixture.cases['inclusive-limit']) do
 if not fixture_ids[id] then
  fixture_ids[id]=true
  local face=fixture.faces[id]
  local record=photo(id,face.valid,nil)
  record.sensor_id=face.sensor_id
  record.timestamp_s=face.second_of_day
  for _,target in ipairs(face.observed_ids) do
   record.observed_features[#record.observed_features+1]={target_id=target,
    requires_privacy_review=id=='x-non-target',bounds_px={4,5,30,40}}
  end
  fixture_photos[#fixture_photos+1]=record
 end
end
source={contract_id='HIST-05',prune_rejected=false,mode='Technical',privacy_masks_applied=false,
 artifacts={batch('shared-inclusive-limit',100,99,fixture_photos)}}
local expected_scope=GSA.bus_inventory.scope(fixture.cases['inclusive-limit'],fixture.faces)
assert(expected_scope.valid_face_count==9 and #expected_scope.fraction_face_ids==10
 and expected_scope.valid_image_fraction==.9 and expected_scope.valid_image_fraction_passed)
local orig=J.encode(source.artifacts)
local pending=run()
assert(pending[1] and not pending[2].privacy.privacy_compliant)
assert(J.encode(pending[2].privacy.pending_unmasked_target_ids)=='["x-non-target:unrelated-street-feature"]')
local scope=GSA.bus_inventory.scope(pending[2].product.selected_sample_ids,fixture.faces)
assert(J.encode(scope)==J.encode(expected_scope))
source.privacy_masks_applied=true
local masked=run()
assert(masked[1] and masked[2].privacy.privacy_compliant and masked[2].privacy.applied_mask_count==1)
assert(J.encode(masked[2].product.selected_sample_ids)==J.encode(pending[2].product.selected_sample_ids))
assert(J.encode(GSA.bus_inventory.scope(masked[2].product.selected_sample_ids,fixture.faces))==J.encode(expected_scope))
for id in pairs(fixture_ids) do
 local rawhash=masked[2].privacy.before_thumbnail_sha256_by_sample_id[id]
 local derivedhash=masked[2].privacy.after_thumbnail_sha256_by_sample_id[id]
 assert(rawhash==pending[2].privacy.before_thumbnail_sha256_by_sample_id[id])
 assert((rawhash~=derivedhash)==(id=='x-non-target'))
end
assert(J.encode(source.artifacts)==orig)
print('GSA_MTA_BUS_PHOTO_PRIVACY_PRODUCT_PASS 7')
