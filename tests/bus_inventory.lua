if arg and arg[1] then
    dofile(arg[1]..'/core/bus_lane.lua')
    dofile(arg[1]..'/core/bus_inventory.lua')
end
local I=GSA.bus_inventory
local ids={'bus_stop_port_01','bus_stop_port_02','bus_stop_port_03',
    'bus_stop_waterfront_01','bus_stop_waterfront_02','bus_stop_waterfront_03'}
local input={selection={},faces={},reconstructed={},estimated_checks={},check_truth={},
    format={schema_version=1,delivery_format='gsa_bundle_v1',full_texture_persisted=false}}
local function add(id,sensor,t,valid,targets)
    input.selection[#input.selection+1]=id
    input.faces[id]={sensor_id=sensor,second_of_day=t,valid=valid,observed_ids=targets,
        requires_privacy_review={},privacy_masks={},full_texture_persisted=false,
        thumbnail={full_texture_persisted=false}}
    return input.faces[id]
end

for i=1,9 do add('p'..i,'camera-360-front',i==9 and 57599 or 35999+i,true,{ids[(i-1)%6+1]}) end
input.faces.p1.observed_ids={ids[1],ids[2]}
input.selection[#input.selection+1]='p1'
add('bad1','camera-360-back',48000,false,{ids[6]})
add('early','camera-360-front',35999,true,{ids[1]})
add('closed','camera-360-front',57600,true,{ids[3]})
add('other-camera','camera-front',42000,true,{ids[5]})
local unrelated=add('other-feature','camera-360-front',42001,false,{'unrelated'})
for i,id in ipairs(ids) do input.reconstructed[id]={confirmed=true,status='resolved',enu_m={i,0,0}} end
for i=1,3 do
    local id='check'..i
    input.check_truth[id]={i*10,1,2}
    input.estimated_checks[id]={i*10+6,1,2}
end
local r=I.review(input)
assert(#r.full_selected_sweep_ids==14 and #r.fraction_face_ids==10 and r.valid_face_count==9
    and r.valid_image_fraction==.9 and r.intermediate_inventory_passed and r.absolute_rmse_m==6)
assert(r.completed==nil and r.eligible_for_kombi==nil and r.full_corridor_passed==nil)
unrelated.requires_privacy_review={'fictional_plate'}
r=I.review(input)
assert(r.valid_image_fraction_passed and r.format_valid and not r.privacy_redacted and not r.intermediate_inventory_passed)
unrelated.privacy_masks={{target_id='fictional_plate',applied=true}}
unrelated.thumbnail.full_texture_persisted=true
r=I.review(input)
assert(r.valid_image_fraction_passed and r.privacy_redacted and not r.format_valid and not r.intermediate_inventory_passed)
unrelated.thumbnail.full_texture_persisted=false
input.reconstructed[ids[6]].status='unresolved'
r=I.review(input)
assert(r.valid_image_fraction_passed and r.absolute_rmse_passed and not r.all_required_features
    and #r.missing_stop_ids==1 and r.missing_stop_ids[1]==ids[6])
input.reconstructed[ids[6]].status='resolved'
input.estimated_checks.check3=nil
r=I.review(input)
assert(r.all_required_features and r.independent_check_count==2 and not r.absolute_rmse_passed)
input.estimated_checks.check3={36.01,1,2}
r=I.review(input)
assert(r.all_required_features and r.independent_check_count==3 and not r.absolute_rmse_passed and r.absolute_rmse_m>6)
input.estimated_checks.check3={36,1,2}
add('bad2','camera-360-back',54000,false,{ids[6]})
r=I.review(input)
assert(r.valid_face_count==9 and #r.fraction_face_ids==11 and not r.intermediate_inventory_passed
    and r.privacy_redacted and r.format_valid and r.absolute_rmse_passed and r.all_required_features)
print('PASS HIST-05 intermediate inventory: exact face scope, full-sweep privacy/format, six resolved stops and 6 m independent checks')
