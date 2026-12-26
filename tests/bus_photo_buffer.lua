GSA={}
for _,m in ipairs({'codec','bus_photo_buffer','bus_photo_offload','bus_photo_batch'}) do
    -- Buffer is independent of the original offload metadata module.
    dofile('resources/gsa/core/'..m..'.lua')
end
local B,J=GSA.bus_photo_buffer,GSA.codec
local pending=B.new()
assert(pending.latest_timestamp()==nil)
local empty=assert(pending.inspect_pending_loss())
assert(empty.current() and empty.count==0 and #empty.snapshot()==0)
local one={sample_id='a',sensor_id='cam_l',timestamp_s=2,quality_pass=false,packet={raw='a',empty=J.empty_object,unknown=J.null}}
local two={sample_id='b',sensor_id='cam_r',timestamp_s=1.5,quality_pass=true,packet={raw='b'}}
assert(select(2,pending:append(one,0))=='capacity')
assert(pending:append(one,2)==1)
assert(pending:append(two,1)==1 and pending.latest_timestamp()==2)
assert(not empty.current() and select(2,empty.snapshot())=='stale_loss_witness')
local loss=assert(pending.inspect_pending_loss())
assert(loss.current() and loss.count==2)
local loss_data=loss.snapshot()
loss_data[1].packet.raw='altered'
loss_data[2].sample_id='replacement'
assert(loss.snapshot()[1].packet.raw=='a' and loss.snapshot()[2].sample_id=='b')
assert(pending.count()==2)
assert(select(2,pending:append(one,1))=='duplicate_photo')
one.packet.raw='mutated';assert(pending.pending_snapshot()[1].packet.raw=='a')
assert(J.encode(pending.pending_snapshot()[1].packet)=='{\"empty\":{},\"raw\":\"a\",\"unknown\":null}')
local leased=assert(pending:lease_pending('batch'))
assert(not loss.current() and select(2,loss.snapshot())=='stale_loss_witness')
assert(select(2,pending.inspect_pending_loss())=='offloading')
assert(select(2,pending:append({sample_id='c'},1))=='offloading')
assert(select(2,pending:lease_pending('other'))=='offloading')
local original={position_enu={0,0,0},anchors={{object_class='office_entry',object_id='point',position_enu={0,0,1}}},
    pending_sample_ids={'fake'},protected_sample_ids={'old'},active_contract=true,state_after_clock='Coletando',
    storage_units_used=2,remaining_autonomy_s=3,gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
local state,source=leased.inputs(original,40100)
assert(table.concat(state.pending_sample_ids,',')=='a,b' and original.pending_sample_ids[1]=='fake')
assert(GSA.bus_photo_batch.metadata(source).start_s==1.5)
source.pending_photos[1].packet.raw='changed'
assert(leased.inputs(original,40100).pending_sample_ids[1]=='a')
assert(pending.pending_snapshot()[1].packet.raw=='a')
assert(leased.pause())
assert(select(2,pending.inspect_pending_loss())=='resolve_prior_offload')
assert(not leased.current() and leased.inputs(original,40200)==nil)
assert(select(2,pending:append(two,1))=='resolve_prior_offload')
assert(select(2,pending:lease_pending('other'))=='resolve_prior_offload')
local retry=assert(pending:lease_pending('batch'))
local rs,src=retry.inputs(original,40200)
assert(src.pending_photos[1].packet.raw=='a' and src.calendar_receipt_s==40200)
local receipt={id='batch',contract='HIST-05',sha256=string.rep('a',64),protected_at_s=40100,
    transition=GSA.bus_photo_offload.transition(rs,'Executed')}
assert(select(2,retry.release_verified(receipt,function()return false end))=='campaign_unverified')
assert(pending.count()==2)
local wrong=J.decode(J.encode(receipt));wrong.transition.protected_sample_ids[2]='wrong'
assert(select(2,retry.release_verified(wrong,function()return true end))=='receipt_mismatch')
assert(pending.count()==2)
assert(retry.release_verified(receipt,function(row)return row.id=='batch' end)==2)
assert(pending.count()==0 and pending.latest_timestamp()==nil and not retry.current())
local settled=assert(pending.inspect_pending_loss())
assert(settled.current() and settled.count==0 and #settled.snapshot()==0 and not empty.current())
assert(select(2,pending:append(two,1))=='duplicate_photo' and settled.current())
assert(select(2,pending:append(two,1))=='duplicate_photo')
assert(select(2,retry.release_verified(receipt,function()return true end))=='stale_lease')
local group=B.new()
assert(select(2,group:append_group({one,two},1))=='capacity' and group.count()==0)
assert(select(2,group:append_group({one,one},2))=='duplicate_photo' and group.count()==0)
assert(select(2,group:append_group({one,{sample_id='invalid'}},2))=='invalid_photo' and group.count()==0)
assert(group:append_group({one,two},2)==2 and group.count()==2)
local group_lease=assert(group:lease_pending('group'))
assert(select(2,group:append_group({one,two},2))=='offloading' and group.count()==2)
assert(group_lease.pause() and select(2,group:append_group({one,two},2))=='resolve_prior_offload')
local lost_buffer=B.new()
assert(lost_buffer:append_group({one,two},2)==2)
local proof=assert(lost_buffer.inspect_pending_loss())
assert(select(2,proof.discard_verified_loss(function()return false end))=='unverified_loss')
assert(select(2,proof.discard_verified_loss(function()error('authority failed')end))=='unverified_loss')
assert(lost_buffer.count()==2 and proof.current())
local three={sample_id='c',sensor_id='cam_l',timestamp_s=3,quality_pass=true}
assert(select(2,proof.discard_verified_loss(function()assert(lost_buffer:append(three,1)==1);return true end))=='stale_loss_witness')
local final=assert(lost_buffer.inspect_pending_loss())
local gone=assert(final.discard_verified_loss(function()return true end))
assert(table.concat(gone,',')=='a,b,c' and lost_buffer.count()==0 and not final.current())
assert(select(2,final.discard_verified_loss(function()return true end))=='stale_loss_witness')
assert(select(2,lost_buffer:append(one,1))=='duplicate_photo')
print('GSA_MTA_BUS_PENDING_LOSS_COMMIT_PASS 6')
print('GSA_MTA_BUS_ATOMIC_FACE_GROUP_PASS 6')
print('GSA_MTA_BUS_PENDING_LOSS_PREFLIGHT_PASS 6')
print('GSA_MTA_BUS_PHOTO_BUFFER_PASS')
