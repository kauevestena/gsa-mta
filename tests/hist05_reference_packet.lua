GSA={}
for _,name in ipairs({'codec','science','navigation','camera','panoramic_visibility','panoramic_quality','bus_lane',
    'bus_reference_thumbnail','bus_reference_sweep','bus_capture_readiness','bus_sweep_outcomes',
    'bus_observed_nav','bus_observation_clock','bus_photo_offload','bus_photo_batch','bus_reference_packet'}) do
    dofile('resources/gsa/core/'..name..'.lua')
end
local J,M,Clock=GSA.codec,GSA.bus_reference_packet,GSA.bus_observation_clock
local f=assert(io.open('tests/fixtures/hist-05-reference-packet.json','rb'))
local fixture=J.decode(f:read('*a'));f:close()
for _,c in ipairs(fixture.cases) do
    local r,why=M.identity(c)
    if c.expected.reason then assert(not r and why==c.expected.reason,c.id)
    else assert(J.encode(r)==J.encode(c.expected),c.id) end
end
local session=Clock.new()
local N=GSA.navigation
for tick=1,50 do
    local packet=nil
    if tick==20 then
        local t=tick*.01
        packet={gnss={time_s=t,solution='observed',position_enu_m={500901,7401029.5,101},sigma_m=1.4},
            heading_observation={time_s=t,solution='observed',heading_cw_from_north_rad=math.pi/2,sigma_rad=.05}}
    end
    assert(Clock.step(session,tick,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},packet))
end
local h=math.sqrt(.5)
local physical={time_s=.5,position_enu_m={500900,7401030,100},
    body_to_map_xyzw={0,0,-h,h},velocity_enu_mps={0,0,0}}
local resources={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=1594}
local states,environment,sequences={},{},{}
for _,face in ipairs({'front','right','back','left','up','down'}) do
    states[face]={sequence_exhausted=false,pending_queue_count=0}
    environment['camera-360-'..face]={sun_angle_rad=math.pi/3,base_clipping_fraction=.02,lens_obstruction_fraction=0}
    sequences[face]=10
end
states.right.sequence_exhausted=true;states.back.pending_queue_count=1
sequences.front=7;sequences.left=19;sequences.up=1000000
local original=J.encode({resources=resources,states=states,sequences=sequences,session=session})
local attempt=assert(Clock.reference_attempt(session,'car',physical,36000,30,resources,states,function()return false end,environment))
local observation_before=J.encode(attempt)
assert(#attempt.faces==4 and attempt.outcomes.storage_units_used==4)
local packets=assert(M.prepare(attempt,122400,sequences))
assert(#packets==4 and packets[1].sample_id=='camera-360-front_000007'
    and not packets[1].quality_pass and packets[2].sample_id=='camera-360-left_000019' and packets[2].quality_pass
    and packets[3].sample_id=='camera-360-up_1000000')
for i,row in ipairs(packets) do
    assert(row.source=='original_reference_simulation' and row.timestamp_s==122400 and row.navigation_source_time_s==.5)
    assert(row.camera_packet.estimated_pose.time_s==122400)
    assert(J.encode(row.camera_packet.estimated_pose.position_enu_m)==J.encode(attempt.estimated_body_pose.position_enu_m))
    assert(row.camera_packet.estimated_pose.position_enu_m[1]~=physical.position_enu_m[1])
    assert(#row.camera_packet.privacy_masks==0 and row.camera_packet.thumbnail.full_texture_persisted==false)
    assert(row.camera_packet.quality.passed==row.quality_pass)
    assert(#row.camera_packet.thumbnail_rgb_base64==147456 and row.camera_packet.thumbnail_rgb_base64:match('^[A-Za-z0-9+/]+$'))
    assert(row.privacy_approved==nil and row.confirmed==nil and row.protected==nil)
end
local out=assert(arg[1])
local function write(name,bytes)
    local f=assert(io.open(out..'/'..name,'wb'));assert(f:write(bytes));assert(f:close())
end
for i,row in ipairs(packets) do
    write('face-'..i..'.rgb',assert(GSA.bus_reference_sweep.render_reference_thumbnail(attempt,row.sensor_id)))
end
write('packets.json',J.encode(packets))
-- A supplied reference-only preflight can assemble a data-only batch
-- without writing or granting protection. Every record survives exactly.
local ids={} for i,row in ipairs(packets) do ids[i]=row.sample_id end
local state={position_enu={0,0,0},anchors={{object_class='wifi_hotspot',object_id='point',position_enu={0,0,4}}},
    active_contract=true,pending_sample_ids=ids,protected_sample_ids={},state_after_clock='Coletando',
    storage_units_used=#packets,remaining_autonomy_s=0,gimbalina_fled=true,gimbalina_has_fled_to_safety=true}
local batch=assert(GSA.bus_photo_batch.prepare(state,{batch_id='reference-only',contract_id='HIST-05',
    calendar_receipt_s=122500,pending_photos=packets}))
assert(J.encode(J.decode(batch.bytes).photos)==J.encode(packets))
assert(J.encode({resources=resources,states=states,sequences=sequences,session=session})==original)
assert(J.encode(attempt)==observation_before)
packets[1].camera_packet.estimated_pose.position_enu_m[1]=0
assert(J.encode(attempt)==observation_before)
assert(select(2,M.prepare(attempt,122401,sequences))=='reference_calendar_mismatch')
sequences.left=nil
assert(select(2,M.prepare(attempt,122400,sequences))=='invalid_reference_face_identity')
sequences.left=19
local bad=J.decode(J.encode(attempt));bad.faces[2].features[1].requires_privacy_review=true
assert(select(2,M.prepare(bad,122400,sequences))=='sensitive_or_unknown_reference_feature')
local skipped=assert(Clock.reference_attempt(session,'car',physical,36000,29,resources,states,nil,nil))
assert(#assert(M.prepare(skipped,122400,sequences))==0)
print('GSA_MTA_BUS_REFERENCE_PACKET_IDENTITY_PASS 4')
print('GSA_MTA_BUS_REFERENCE_PACKET_PREPARE_PASS 4')
