local harness=dofile("tests/bus_photo_store_callbacks.lua")
for _,name in ipairs({'codec','science','navigation','camera','panoramic_visibility','panoramic_quality','bus_lane',
    'bus_reference_thumbnail','bus_reference_sweep','bus_capture_readiness','bus_sweep_outcomes',
    'bus_observed_nav','bus_observation_clock','bus_photo_offload','bus_photo_batch','bus_reference_packet',
    'bus_photo_buffer','bus_photo_async','bus_field_admission','bus_photo_recovery','bus_photo_office_selection','bus_photo_office_product','authorized_thumbnail','bus_photo_privacy','bus_photo_privacy_product','bus_derived_photo_format','bus_derived_product_async','bus_inventory','bus_photo_office_scope'}) do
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
    if tick==20 or tick==40 then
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
    assert(#row.privacy_masks==0 and type(row.observed_features)=='table' and row.camera_packet.privacy_masks==nil and row.camera_packet.observed_features==nil and row.camera_packet.thumbnail.full_texture_persisted==false)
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
-- Connect these actual modeled packets to the existing reference buffer,
-- callback store and Office selection. The harness is a disposable API
-- double (including its checksum), never a campaign or native receipt.
local store=assert(harness.bind('qa_reference_packet_pipeline'))
harness.set_fault(nil)
local function checksum(bytes)return hash('sha256',bytes) end
local function call(method,...)
    local args={...};local ok,result,calls=nil,nil,0
    args[#args+1]=function(good,value)calls=calls+1;ok,result=good,value end
    local unpack_values=table.unpack or unpack
    method(unpack_values(args));harness.flush()
    assert(calls==1 and ok);return result
end
local buffer=GSA.bus_photo_buffer.new()
for i,row in ipairs(packets) do assert(buffer:append(row,5-i)==1) end
assert(buffer.count()==4)
local lease=assert(buffer:lease_pending('reference-first'))
local leased_state,source=lease.inputs(state,122500)
assert(J.encode(source.pending_photos)==J.encode(packets))
local prepared=assert(GSA.bus_photo_batch.prepare(leased_state,source))
local sha=checksum(prepared.bytes)
call(store.stage,{id=prepared.id,contract='HIST-05',stage='offloading',bytes=prepared.bytes,sha256=sha,saved_at_s=122500})
call(store.commit,prepared.id,prepared.bytes,sha,122501,function()return true end)
local function read(id)return {row=call(store.read,id),manifest=call(store.read_manifest,id)} end
local row_first=read(prepared.id)
assert(buffer.count()==4 and lease.current()) -- no campaign acknowledgement, no release
assert(J.encode(assert(GSA.bus_photo_recovery.reopen_prepared(row_first.row,row_first.manifest,checksum)).photos)==J.encode(packets))
local scope=GSA.bus_photo_office_scope
local first=assert(scope.from_prepared({row_first},{prepared.id},false,'Technical',false,checksum))
assert(#first.full_selected_sweep_ids==4 and #first.fraction_face_ids==1
    and first.valid_face_count==1 and first.valid_image_fraction_passed)
-- A second synthetic reference sweep has the same pose but explicitly
-- poor conditions. All four admitted faces still produce packets.
local bad_environment=J.decode(J.encode(environment))
bad_environment['camera-360-left'].sun_angle_rad=0
local retake=assert(Clock.reference_attempt(session,'car',physical,36000.5,30,resources,states,function()return false end,bad_environment))
local next_sequences={front=8,left=20,up=1000001,down=11}
local second=assert(M.prepare(retake,122400.5,next_sequences))
local second_state=J.decode(J.encode(state));second_state.pending_sample_ids={}
for i,row in ipairs(second) do second_state.pending_sample_ids[i]=row.sample_id end
local prep2=assert(GSA.bus_photo_batch.prepare(second_state,{batch_id='reference-second',contract_id='HIST-05',
    calendar_receipt_s=122600,pending_photos=second}))
local sha2=checksum(prep2.bytes)
call(store.stage,{id=prep2.id,contract='HIST-05',stage='offloading',bytes=prep2.bytes,sha256=sha2,saved_at_s=122600})
call(store.commit,prep2.id,prep2.bytes,sha2,122601,function()return true end)
local row_second=read(prep2.id)
local rows={row_second,row_first}
assert(select(2,scope.from_prepared(rows,{},false,'Technical',false,checksum))=='upload_first')
local mixed=assert(scope.from_prepared(rows,{prepared.id,prep2.id},false,'Technical',false,checksum))
assert(#mixed.full_selected_sweep_ids==8 and #mixed.fraction_face_ids==2 and mixed.valid_face_count==1
    and mixed.valid_image_fraction==.5 and not mixed.valid_image_fraction_passed)
local pruned=assert(scope.from_prepared(rows,{prepared.id,prep2.id},true,'Technical',false,checksum))
assert(#pruned.full_selected_sweep_ids==1 and #pruned.fraction_face_ids==1 and pruned.valid_image_fraction==1)
assert(mixed.privacy_redacted==nil and mixed.format_valid==nil and mixed.intermediate_inventory_passed==nil and buffer.count()==4)
row_second.manifest.sha256=string.rep('f',64)
assert(select(2,scope.from_prepared(rows,{prepared.id,prep2.id},false,'Technical',false,checksum))=='invalid_protected_artifact')
print('GSA_MTA_BUS_REFERENCE_PACKET_OFFICE_CHAIN_PASS 4')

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

-- Trusted field coordinator allocates independent sequence numbers only
-- after atomic admission. Use observed modeled nav, not ideal body truth.
do
    local admission=GSA.bus_field_admission.new()
    local queues={front=0,right=1,back=1,left=0,up=0,down=0}
    local r=assert(admission:admit(session,'car',physical,122400,30,resources,queues,function()return false end,environment))
    assert(r.sample_count==4 and r.storage_units_used==1598 and admission.buffer.count()==4)
    local rows=admission.buffer.pending_snapshot()
    assert(rows[1].sample_id=='camera-360-front_000000' and rows[2].sample_id=='camera-360-left_000000'
        and rows[1].navigation_source_time_s==.5 and rows[1].timestamp_s==122400
        and rows[1].camera_packet.estimated_pose.position_enu_m[1]~=physical.position_enu_m[1])
    assert(not admission:admit(session,'car',physical,122400,30,resources,queues,function()return false end,environment))
    local committed=GSA.bus_field_admission.new()
    local function owned()return true end
    local estimate=assert(Clock.at_shutter(session,physical.time_s))
    local wrong=J.decode(J.encode(estimate));wrong.time_s=physical.time_s+0.01
    assert(select(2,committed:admit_committed(wrong,'car',physical,122400,30,resources,queues,function()return false end,environment,owned))=='invalid_committed_reference_epoch')
    assert(select(2,committed:admit_committed({time_s=physical.time_s},'car',physical,122400,30,resources,queues,function()return false end,environment,owned))=='invalid_committed_reference_epoch')
    assert(committed.buffer.count()==0)
    assert(select(2,committed:admit_committed(nil,'car',physical,122400,30,resources,queues,function()return false end,environment,owned))=='wait_navigation')
    local exact=assert(committed:admit_committed(estimate,'car',physical,122400,30,resources,queues,function()return false end,environment,owned))
    assert(J.encode(exact)==J.encode(r) and J.encode(committed.buffer.pending_snapshot())==J.encode(rows))
    assert(not committed:admit_committed(estimate,'car',physical,122400,30,resources,queues,function()return false end,environment,owned)
        and committed.buffer.count()==4)
    print('GSA_MTA_BUS_COMMITTED_ADMISSION_EXACT_PASS 5')
    -- A prepared visibility callback can revoke its server lease, throw, or
    -- attempt a nested admission/offload. None may advance the shutter or
    -- allocate a sample identity; the valid retry is byte-identical.
    local scoped=GSA.bus_field_admission.new()
    local initial_marks=assert(scoped.watermarks())
    assert(initial_marks.pending_count==0 and initial_marks.last_scheduler_tick==-1
        and initial_marks.last_physical_time_s==-1 and initial_marks.last_calendar_s==-1)
    for _,sensor in pairs(initial_marks.sensors) do
        assert(sensor.next_sequence==0 and not sensor.sequence_exhausted and sensor.pending_queue_count==nil)
    end
    initial_marks.sensors.front.next_sequence=99
    assert(scoped.watermarks().sensors.front.next_sequence==0)
    local alive=true
    local function guard()return alive end
    local function capture(visibility,check)
        return scoped:admit_committed(estimate,'car',physical,122400,30,resources,queues,visibility,environment,check)
    end
    assert(select(2,capture(function()return false end,nil))=='field_host_changed')
    assert(select(2,capture(function()return false end,function()error('revoked')end))=='field_host_changed')
    local called=0
    assert(select(2,capture(function()
        called=called+1;alive=false
        assert(select(2,scoped.watermarks())=='field_admission_busy')
        assert(select(2,capture(function()return false end,owned))=='field_admission_busy')
        assert(select(2,scoped:admit(session,'car',physical,122400,30,resources,queues,function()return false end,environment))=='field_admission_busy')
        assert(not scoped:offload('nested',122400,nil,function(value,why)
            assert(not value and why=='field_admission_busy')
        end))
        return false
    end,guard))=='field_host_changed' and called>0 and scoped.buffer.count()==0)
    alive=true
    assert(select(2,capture(function()error('visibility failed')end,guard))=='field_admission_failed')
    assert(scoped.buffer.count()==0)
    local before_preview=J.encode(scoped.watermarks())
    local function preview(visibility,check)
        return scoped:preview_committed(estimate,'car',physical,122400,30,resources,queues,visibility,environment,check)
    end
    local projected=assert(preview(function()return false end,guard))
    assert(projected.outcomes.storage_units_used==4 and projected.sample_count==nil and projected.sample_ids==nil
        and scoped.buffer.count()==0 and J.encode(scoped.watermarks())==before_preview)
    assert(J.encode(assert(preview(function()return false end,guard)))==J.encode(projected))
    assert(select(2,preview(function()return false end,nil))=='field_host_changed')
    assert(select(2,preview(function()
        assert(select(2,preview(function()return false end,owned))=='field_admission_busy')
        alive=false
        return false
    end,guard))=='field_host_changed')
    assert(scoped.buffer.count()==0 and J.encode(scoped.watermarks())==before_preview)
    alive=true
    local accepted=assert(capture(function()return false end,guard))
    assert(J.encode(accepted)==J.encode(r) and J.encode(scoped.buffer.pending_snapshot())==J.encode(rows))
    assert(J.encode(projected.outcomes)==J.encode(accepted.outcomes))
    assert(select(2,preview(function()error('stale attempt reached visibility')end,guard))=='invalid_or_stale_field_attempt')
    local admitted=assert(scoped.watermarks())
    assert(admitted.source=='owned_field_admission_watermarks' and admitted.pending_count==4
        and admitted.last_scheduler_tick==30 and admitted.last_physical_time_s==.5 and admitted.last_calendar_s==122400
        and admitted.sensors.front.next_sequence==1 and admitted.sensors.right.next_sequence==0
        and admitted.sensors.back.next_sequence==0 and admitted.sensors.left.next_sequence==1)
    assert(admitted.remaining_autonomy_s==nil and admitted.gimbalina_fled==nil and admitted.storage_units_used==nil)
    print('GSA_MTA_BUS_COMMITTED_ADMISSION_GUARD_PASS 5')
    -- A visibility adapter must not rewrite an already validated budget
    -- or shutter epoch when it runs during a modeled acquisition.
    local function copy(v)return J.decode(J.encode(v)) end
    for _,mode in ipairs({'visibility','ownership'}) do
        local detached=GSA.bus_field_admission.new()
        local body,budget=copy(physical),copy(resources)
        local function mutate()
            body.time_s=9;body.position_enu_m[1]=0
            budget.used_storage_units=1600;budget.remaining_autonomy_s=0
        end
        local snapshot=assert(detached:admit_committed(estimate,'car',body,122400,30,budget,queues,
            function()
                if mode=='visibility' then mutate() end
                return false
            end,environment,function()
                if mode=='ownership' then mutate() end
                return true
            end))
        assert(J.encode(snapshot)==J.encode(r))
        assert(J.encode(detached.buffer.pending_snapshot())==J.encode(rows))
        local marks=detached.watermarks()
        assert(marks.last_physical_time_s==.5 and marks.last_scheduler_tick==30 and marks.pending_count==4)
        assert(body.time_s==9 and budget.used_storage_units==1600)
    end
    print('GSA_MTA_BUS_ADMISSION_INPUT_SNAPSHOT_PASS 2')

    for tick=51,100 do assert(Clock.step(session,tick,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},nil)) end
    local later=J.decode(J.encode(physical));later.time_s=1
    local full={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=1598}
    assert(select(2,admission:admit(session,'car',later,122401,60,full,queues,function()return false end,environment))=='virtual_storage_full')
    local free={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=4}
    local pause=assert(admission.buffer:lease_pending('field'))
    assert(select(2,admission:admit(session,'car',later,122401,60,free,queues,function()return false end,environment))=='offloading')
    assert(admission.buffer.count()==4 and pause.current())
    -- Independent session for successive captured face ordinals:
    local owner={career_id='qa_field_offload',assignment_id='field-session'}
    local next=assert(GSA.bus_field_admission.new(owner))
    local ready={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=0}
    local one=assert(next:admit(session,'car',later,122401,60,ready,queues,function()return false end,environment))
    assert(one.sample_count==4 and next.buffer.count()==4)
    local same_time=GSA.bus_field_admission.new()
    assert(same_time:admit_committed(assert(Clock.at_shutter(session,later.time_s)),
        'car',later,122401,60,ready,queues,function()return false end,environment,owned).sample_count==4)
    for tick=101,150 do assert(Clock.step(session,tick,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},nil)) end
    local last=J.decode(J.encode(later));last.time_s=1.5
    queues.right=0;queues.back=0
    local before_calendar=J.encode(next.buffer.pending_snapshot())
    assert(select(2,next:admit(session,'car',last,122400.9,90,free,queues,
        function()error('backward calendar must be rejected before visibility')end,environment))=='invalid_or_stale_field_attempt')
    assert(J.encode(next.buffer.pending_snapshot())==before_calendar)
    local last_estimate=assert(Clock.at_shutter(session,last.time_s))
    assert(select(2,same_time:admit_committed(last_estimate,'car',last,122400.9,90,free,queues,
        function()return false end,environment,owned))=='invalid_or_stale_field_attempt')
    assert(same_time.buffer.count()==4)
    assert(same_time:admit_committed(last_estimate,'car',last,122401,90,free,queues,
        function()return false end,environment,owned).sample_count==6)
    assert(same_time.buffer.pending_snapshot()[5].timestamp_s==122401
        and same_time.buffer.pending_snapshot()[5].sample_id=='camera-360-front_000001')
    assert(select(2,next:preview_committed(last_estimate,'car',last,122402,90,ready,queues,
        function()error('impossible storage reached visibility')end,environment,owned))=='invalid_or_stale_field_attempt')
    assert(next.buffer.count()==4)
    local two=assert(next:admit(session,'car',last,122402,90,free,queues,function()return false end,environment))
    local all=next.buffer.pending_snapshot()
    assert(two.sample_count==6 and two.storage_units_used==10 and #all==10 and all[5].sample_id=='camera-360-front_000001'
        and all[6].sample_id=='camera-360-right_000000' and all[7].sample_id=='camera-360-back_000000')
    assert(free.used_storage_units==4 and next.buffer.count()==10)
    local no_nav=J.decode(J.encode(last)); no_nav.time_s=1.51
    local ten={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=10}
    assert(select(2,next:admit(session,'car',no_nav,122403,91,ten,queues,function()return false end,environment))=='wait_navigation')
    assert(Clock.step(session,151,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},nil))
    local off=assert(next:admit(session,'car',no_nav,122403,91,ten,queues,function()return false end,environment))
    assert(off.sample_count==0 and off.storage_units_used==10 and next.buffer.count()==10)
    local empty_epoch=assert(next.watermarks())
    assert(empty_epoch.pending_count==10 and empty_epoch.last_calendar_s==122403
        and empty_epoch.last_scheduler_tick==91 and empty_epoch.sensors.front.next_sequence==2)
    for tick=152,200 do assert(Clock.step(session,tick,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},nil)) end
    local end_pose=J.decode(J.encode(last));end_pose.time_s=2
    assert(select(2,next:admit(session,'car',end_pose,122402.9,120,ten,queues,
        function()return false end,environment))=='invalid_or_stale_field_attempt')
    assert(next.buffer.count()==10)
    assert(next:admit(session,'car',end_pose,122404,120,ten,queues,function()return false end,environment).sample_count==6)
    print('GSA_MTA_BUS_FIELD_CALENDAR_ORDER_PASS 4')
    assert(next.buffer.pending_snapshot()[11].sample_id=='camera-360-front_000002')
    print('GSA_MTA_BUS_FIELD_ADMISSION_PASS 8')
    -- Field admission and asynchronous custody compose without test-side
    -- manual leasing. A separate host-confirmed campaign receipt is still
    -- required before the actual captured records can leave this buffer.
    local field_store=assert(harness.bind('qa_field_offload'))
    local field_state={position_enu={0,0,0},anchors={{object_class='wifi_hotspot',object_id='corner',position_enu={0,0,4}}},
        active_contract=true,state_after_clock='Coletando',storage_units_used=16,remaining_autonomy_s=10,
        protected_sample_ids={},gimbalina_fled=false,gimbalina_has_fled_to_safety=false}
    dofile('resources/gsa/server/bus_campaign_protection.lua')
    local account={name='qa_field_offload',data={}}
    local guest={name='guest',data={},guest=true}
    local player={account=account}
    local mode='ok'
    function isElement(p)return p==player end
    function getElementType(p)return p==player and 'player' or nil end
    function getPlayerAccount(p)return p.account end
    function isGuestAccount(a)return a.guest==true end
    function getAccountName(a)return a.name end
    function getAccountData(a,k)return a.data[k] or false end
    function setAccountData(a,k,v)
        if mode=='false_success' then return true end
        a.data[k]=v
        if mode=='lost_ack' then return false end
        return true
    end
    local assignment_state={id='field-session',contract='HIST-05',variant='ordinary',state_after_clock='Coletando',expired=false}
    local adapter=assert(GSA.bus_campaign_protection.bind(player,'field-session',function()return assignment_state end))
    assert(#adapter.inspect().batches==0)
    local empty_calls=0
    assert(adapter.office_recipe(field_store,false,function(r,e)
        empty_calls=empty_calls+1
        assert(not e and r.status=='upload_first' and #r.selected_sample_ids==0)
    end))
    assert(empty_calls==1)
    local recovered_empty=0
    assert(adapter.recovery_scope(field_store,function(r,e)
        recovered_empty=recovered_empty+1
        assert(not e and r.assignment_id=='field-session' and #r.batch_ids==0 and #r.protected_sample_ids==0
            and #r.protected_photo_identities==0 and r.last_protected_calendar_s==-1)
    end))
    harness.flush();assert(recovered_empty==1)
    local authorized=true
    local registration=false
    local registrations=0
    local host={store=field_store,hash=checksum,
        snapshot=function()return field_state end,valid=function()return authorized end,owner=function()return owner end,
        register=function(receipt)
            registrations=registrations+1
            if not registration then return false end
            local same=assert(harness.payloads['qa_field_offload/'..receipt.id])
            assert(same.digest==receipt.sha256 and same.payload~=nil)
            if registration=='wrong' then return {id=receipt.id,contract=receipt.contract,sha256=string.rep('0',64)} end
            local witnessed=adapter.register(receipt)
            return witnessed
        end}
    local count,reply,err=0,nil,nil
    local function done(r,e)count=count+1;reply,err=r,e end
    field_state.position_enu={10.01,0,0}
    next:offload('bad',122405,host,done)
    assert(count==1 and err=='upload_location' and next.buffer.count()==16)
    field_state.position_enu={10,0,0}
    count=0
    next:offload('backdated',122403.9,host,done)
    harness.flush()
    assert(count==1 and err=='field_transfer_precedes_capture' and registrations==0 and next.buffer.count()==16
        and not harness.payloads['qa_field_offload/13-field-session-backdated'])
    count=0
    next:offload('invalid-calendar',math.huge,host,done)
    harness.flush()
    assert(count==1 and err=='invalid_field_transfer_calendar' and registrations==0 and next.buffer.count()==16)
    count=0
    assert(next:offload('field-1',122405,host,done))
    authorized=false
    harness.flush()
    assert(count==1 and err=='lease_lost' and registrations==0 and next.buffer.count()==16)
    authorized=true;count=0
    owner.career_id='another-career'
    next:offload('field-1',122406,host,done)
    assert(count==1 and err=='field_host_changed' and next.buffer.count()==16)
    owner.career_id='qa_field_offload'
    count=0
    assert(next:offload('field-1',122406,host,done))
    harness.flush()
    assert(count==1 and err=='campaign_unverified' and registrations==1 and next.buffer.count()==16)
    local retained=assert(harness.payloads['qa_field_offload/13-field-session-field-1'])
    local payload_before=retained.payload
    -- A stored receipt that predates its own exact protected acquisition
    -- cannot authorize campaign registration, even on an idempotent retry.
    local early_manifest=assert(harness.manifests['qa_field_offload/13-field-session-field-1'])
    local saved_at=early_manifest.saved_at
    early_manifest.saved_at=122403.9
    count=0
    assert(next:offload('field-1',122407,host,done));harness.flush()
    assert(count==1 and err=='field_receipt_precedes_capture' and registrations==1
        and next.buffer.count()==16 and retained.payload==payload_before)
    early_manifest.saved_at=saved_at
    print('GSA_MTA_BUS_FIELD_CUSTODY_CALENDAR_PASS 3')
    count=0
    next:offload('other',122407,host,done)
    assert(count==1 and err=='resolve_prior_offload' and next.buffer.count()==16)
    registration='wrong';count=0
    assert(next:offload('field-1',122408,host,done))
    harness.flush()
    assert(count==1 and err=='campaign_unverified' and next.buffer.count()==16 and registrations==2)
    registration=true;count=0;mode='false_success'
    assert(next:offload('field-1',122409,host,done))
    harness.flush()
    assert(count==1 and err=='campaign_unverified' and #adapter.inspect().batches==0 and next.buffer.count()==16)
    player.account=guest
    assert(not adapter.inspect())
    player.account=account
    count=0;mode='lost_ack'
    assert(next:offload('field-1',122410,host,done))
    harness.flush()
    assert(count==1 and err==nil and reply.released_count==16 and next.buffer.count()==0 and registrations==4)
    assert(reply.receipt.custody_status=='IdempotentNoOp' and reply.receipt.protected_at_s==122406
        and reply.receipt.transition.remaining_autonomy_s==10 and reply.receipt.transition.storage_units_used==0
        and harness.payloads['qa_field_offload/13-field-session-field-1'].payload==payload_before and field_state.storage_units_used==16)
    local offloaded=assert(next.watermarks())
    assert(offloaded.pending_count==0 and offloaded.last_calendar_s==122404 and offloaded.sensors.front.next_sequence==3)
    local durable=assert(adapter.inspect())
    assert(#durable.batches==1 and #durable.protected_sample_ids==16)
    local exact=assert(adapter.register(reply.receipt))
    assert(exact.sha256==reply.receipt.sha256 and #adapter.inspect().batches==1)
    local conflict=J.decode(J.encode(reply.receipt),true);conflict.sha256=string.rep('0',64)
    assert(not adapter.register(conflict) and #adapter.inspect().batches==1)
    assignment_state.expired=true
    assert(not adapter.inspect() and not adapter.register(reply.receipt))
    assignment_state.expired=false
    local second_account={name='other_career',data={}}
    player.account=second_account
    assert(not adapter.inspect() and not adapter.register(reply.receipt))
    player.account=account
    -- A real second modeled field group continues sequence IDs and the
    -- independently persisted ordered batch registry, without replacing
    -- the first receipt or trusting account data after a corrupt write.
    for tick=201,250 do assert(Clock.step(session,tick,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},nil)) end
    local newer=J.decode(J.encode(end_pose));newer.time_s=2.5
    local empty_units={gimbalina_fled=false,remaining_autonomy_s=10,used_storage_units=0}
    assert(next:admit(session,'car',newer,122411,150,empty_units,queues,function()return false end,environment).sample_count==6)
    field_state.storage_units_used=6;field_state.protected_sample_ids=durable.protected_sample_ids
    count=0;mode='ok'
    assert(next:offload('field-2',122412,host,done));harness.flush()
    assert(count==1 and reply.released_count==6 and next.buffer.count()==0)
    local second=assert(adapter.inspect())
    assert(#second.batches==2 and #second.protected_sample_ids==22
        and second.batches[1].id==durable.batches[1].id and second.batches[1].sha256==durable.batches[1].sha256)
    for i,id in ipairs(durable.protected_sample_ids) do assert(second.protected_sample_ids[i]==id) end
    local k;for name in pairs(account.data) do k=name end
    local ledger_bytes=account.data[k]
    local function office(prune,change,store)
        local calls,value,why=0,nil,nil
        adapter.office_recipe(store or field_store,prune,function(r,e)calls=calls+1;value,why=r,e end)
        if change then change() end
        harness.flush()
        assert(calls==1)
        return value,why
    end
    local full=assert(office(false))
    assert(full.status=='ready_for_recipe' and #full.batch_ids==2 and #full.selected_sample_ids==22)
    assert(J.encode(full.selected_sample_ids)==J.encode(second.protected_sample_ids))
    local pruned=assert(office(true))
    assert(#pruned.selected_sample_ids>0 and #pruned.selected_sample_ids<=22)
    assert(account.data[k]==ledger_bytes)
    assert(select(2,office(false,function()player.account=guest end))=='office_scope_changed')
    player.account=account
    assignment_state.revision=1
    assert(select(2,office(false,function()assignment_state.revision=2 end))=='office_scope_changed')
    assert(select(2,office(false,function()assignment_state.expired=true end))=='office_scope_changed')
    assignment_state.expired=false
    local other_store=assert(harness.bind('other_career'))
    assert(select(2,office(false,nil,other_store))=='invalid_office_scope')
    local mid='qa_field_offload/'..second.batches[2].id
    local manifest=harness.manifests[mid]
    harness.manifests[mid]=nil
    assert(select(2,office(false))=='unverified_office_batch')
    harness.manifests[mid]=manifest
    local saved_payload=harness.payloads[mid].payload
    harness.payloads[mid].payload=saved_payload..' '
    assert(select(2,office(false))=='unverified_office_batch')
    harness.payloads[mid].payload=saved_payload
    local original_time=manifest.saved_at
    manifest.saved_at=original_time+1
    assert(select(2,office(false))=='unverified_office_batch')
    manifest.saved_at=original_time
    local swapped=J.decode(ledger_bytes,true)
    swapped.batches[2].sample_ids[1]='other-sample'
    swapped.protected_sample_ids[17]='other-sample'
    account.data[k]=J.encode(swapped)
    assert(select(2,office(false))=='unverified_office_batch')
    account.data[k]=ledger_bytes
    assert(select(2,office(false,function()account.data[k]=J.encode(swapped) end))=='office_scope_changed')
    account.data[k]=ledger_bytes
    assert(GSA.codec.encode(assert(office(false)))==GSA.codec.encode(full))
    print('GSA_MTA_BUS_ACCOUNT_OFFICE_READ_PASS 13')
    local function review(prune,change)
        local calls,value,why=0,nil,nil
        adapter.office_review(field_store,prune,function(r,e)calls=calls+1;value,why=r,e end)
        if change then change() end
        harness.flush()
        assert(calls==1)
        return value,why
    end
    local reviewed=assert(review(false))
    assert(reviewed.scope.source=='protected_reference_records'
        and #reviewed.scope.full_selected_sweep_ids==22)
    assert(J.encode(reviewed.product.selected_sample_ids)==J.encode(full.selected_sample_ids))
    assert(J.encode(reviewed.product.confirmed_masks_by_sample_id)=='{}')
    assert(#reviewed.geometry==#GSA.bus_lane.required_stop_ids())
    for i,r in ipairs(reviewed.geometry) do
        assert(r.source=='protected_reference_records' and r.target_id==GSA.bus_lane.required_stop_ids()[i])
        if r.sample_ids then assert(#r.sample_ids==2 and r.convergence_rad>=math.rad(5)) end
    end
    assert(reviewed.scope.privacy_redacted==nil and reviewed.scope.format_valid==nil
        and reviewed.scope.intermediate_inventory_passed==nil and reviewed.reward==nil)
    local reviewed_pruned=assert(review(true))
    assert(J.encode(reviewed_pruned.product.selected_sample_ids)==J.encode(pruned.selected_sample_ids))
    -- The private count-only view must use the exact same protected scope
    -- while avoiding unnecessary ray reconstruction for an aggregate.
    local function fraction(prune,change,store)
        local calls,value,why=0,nil,nil
        adapter.office_fraction(store or field_store,prune,function(r,e)calls=calls+1;value,why=r,e end)
        if change then change() end
        harness.flush();assert(calls==1)
        return value,why
    end
    local triangulate=GSA.camera.triangulate
    GSA.camera.triangulate=function()error('count-only preview must not triangulate')end
    assert(J.encode(assert(fraction(false)))==J.encode(reviewed.scope))
    assert(J.encode(assert(fraction(true)))==J.encode(reviewed_pruned.scope))
    assert(select(2,fraction(false,nil,other_store))=='invalid_office_scope')
    harness.manifests[mid]=nil
    assert(select(2,fraction(false))=='unverified_office_batch')
    harness.manifests[mid]=manifest
    assert(select(2,fraction(false,function()assignment_state.revision=4 end))=='office_scope_changed')
    assert(account.data[k]==ledger_bytes)
    GSA.camera.triangulate=triangulate
    print('GSA_MTA_BUS_OFFICE_FRACTION_EXACT_PASS 5')
    harness.manifests[mid]=nil
    assert(select(2,review(false))=='unverified_office_batch')
    harness.manifests[mid]=manifest
    assert(select(2,review(false,function()assignment_state.revision=5 end))=='office_scope_changed')
    assert(account.data[k]==ledger_bytes)
    -- Protected privacy calculation remains private and is invalidated even
    -- after the authoritative read, while scheduled photo processing runs.
    local function privacy(prune,mode,confirmed,revoke,caller_current)
        local q,calls,value,why={},0,nil,nil
        adapter.office_privacy(field_store,prune,mode,confirmed,function(fn)
            q[#q+1]=fn;assert(#q==1)
        end,function(r,e)calls=calls+1;value,why=r,e end,caller_current)
        harness.flush()
        local ticks=0
        while #q>0 do
            ticks=ticks+1; local fn=table.remove(q,1)
            if ticks==2 and revoke then revoke() end
            fn();assert(ticks<=23)
        end
        assert(calls==1)
        return value,why,ticks
    end
    local masked=assert(privacy(false,'Arcade',false))
    assert(#masked.product.product_samples==22 and masked.privacy.privacy_compliant)
    assert(masked.privacy.total_sensitive_regions==masked.privacy.applied_mask_count)
    local checked=assert(privacy(true,'Technical',true))
    assert(J.encode(checked.product.selected_sample_ids)==J.encode(pruned.selected_sample_ids))
    assert(checked.privacy.privacy_compliant)
    local _,stale=privacy(false,'Arcade',false,function()assignment_state.revision=6 end)
    assert(stale=='office_scope_changed')
    local _,shift=privacy(false,'Arcade',false,function()account.data[k]=J.encode(swapped) end)
    assert(shift=='office_scope_changed');account.data[k]=ledger_bytes
    assert(account.data[k]==ledger_bytes and harness.payloads[mid].payload==saved_payload)
    print('GSA_MTA_BUS_PROTECTED_PRIVACY_PASS 4')
    local allowed=true
    local _,canceled=privacy(false,'Arcade',false,function()allowed=false end,function()return allowed end)
    assert(canceled=='privacy_selection_changed')
    print('GSA_MTA_BUS_PROTECTED_PRIVACY_CALLER_CANCEL_PASS 1')
    do
    local function private_stage(revoke,wrong_scope,collision)
        local q,calls,value,why,rows={},0,nil,nil,{}
        local stage_id='private_attempt'
        local available,discarded,receipt=true,0,nil
        local function later(fn)q[#q+1]=fn;assert(#q==1)end
        local staging={scope=function()return wrong_scope and 'other' or 'qa_field_offload','field-session' end,
            begin=function(id,done)assert(id==stage_id);later(function()done(not collision)end) end,
            append=function(id,i,row,done)assert(id==stage_id and i==#rows+1);rows[i]=row;later(function()done(true)end)end,
            read=function(id,i,done)assert(id==stage_id);later(function()done(true,rows[i])end)end,
            discard=function(id,done)assert(id==stage_id);discarded=discarded+1;rows={};later(function()done(true)end)end,
            seal=function(id,bytes,sha,n,done)assert(id==stage_id and n==#rows);receipt={bytes=bytes,sha256=sha};later(function()done(true)end)end,
            read_manifest=function(id,done)assert(id==stage_id);later(function()done(true,receipt)end)end}
        adapter.office_private_stage(field_store,true,'Arcade',false,later,staging,stage_id,
            function(r,e)calls=calls+1;value,why=r,e end,function()return available end)
        harness.flush()
        local ticks=0
        while #q>0 do
            ticks=ticks+1;local fn=table.remove(q,1)
            if ticks==3 and revoke=='caller' then available=false end
            if ticks==3 and revoke=='ledger' then account.data[k]=J.encode(swapped) end
            fn();assert(ticks<120)
        end
        assert(calls==1)
        return value,why,rows,discarded
    end
    local private,err,private_rows,discarded=private_stage()
    assert(private and not err and discarded==0 and #private_rows==#pruned.selected_sample_ids)
    assert(private.stage=='private_attempt' and private.manifest.full_texture_persisted==false)
    assert(private.manifest.source=='private_reference_derivative_stage' and private.reward==nil)
    local _,wrong,_,d=private_stage(nil,true);assert(wrong=='invalid_stage_scope' and d==0)
    local _,collision,_,d=private_stage(nil,false,true);assert(collision=='stage_unavailable' and d==0)
    local _,cancel,clean,d=private_stage('caller');assert(cancel=='product_selection_changed' and #clean==0 and d==1)
    local _,shifted,clean,d=private_stage('ledger');assert(shifted=='office_scope_changed' and #clean==0 and d==1)
    account.data[k]=ledger_bytes
    assert(account.data[k]==ledger_bytes and harness.payloads[mid].payload==saved_payload)
    print('GSA_MTA_BUS_PROTECTED_PRIVATE_STAGE_PASS 5')
    end
    -- Reconnect can seed only from exactly matching durable inventory,
    -- not a successful Office read which omitted other interrupted rows.
    local function recovery(change,store)
        local calls,value,why=0,nil,nil
        adapter.recovery_scope(store or field_store,function(r,e)calls=calls+1;value,why=r,e end)
        if change then change() end
        harness.flush()
        assert(calls==1)
        return value,why
    end
    -- Reconnect must independently reject an impossible receipt even
    -- when the ledger, manifest and verified payload otherwise agree.
    local receipt_before=manifest.saved_at
    local early_ledger=J.decode(ledger_bytes,true)
    early_ledger.batches[2].protected_at_s=122410.9
    manifest.saved_at=122410.9
    account.data[k]=J.encode(early_ledger)
    local unchanged_early=account.data[k]
    assert(select(2,recovery())=='field_receipt_precedes_capture')
    assert(select(2,office(false))=='field_receipt_precedes_capture')
    assert(select(2,review(false))=='field_receipt_precedes_capture')
    assert(select(2,fraction(false))=='field_receipt_precedes_capture')
    assert(account.data[k]==unchanged_early and manifest.saved_at==122410.9
        and harness.payloads[mid].payload==saved_payload)
    -- Equal acquisition/receipt calendar is permitted.
    manifest.saved_at=122411
    early_ledger.batches[2].protected_at_s=122411
    account.data[k]=J.encode(early_ledger)
    assert(recovery().last_protected_calendar_s==122411)
    manifest.saved_at=receipt_before
    account.data[k]=ledger_bytes
    print('GSA_MTA_BUS_RECOVERY_RECEIPT_CALENDAR_PASS 5')
    local seed=assert(recovery())
    assert(seed.assignment_id=='field-session' and seed.career_id=='qa_field_offload'
        and J.encode(seed.batch_ids)==J.encode(full.batch_ids))
    assert(J.encode(seed.protected_sample_ids)==J.encode(second.protected_sample_ids))
    seed.protected_sample_ids[1]='modified';assert(J.encode(assert(recovery()).protected_sample_ids)==J.encode(second.protected_sample_ids))
    local orphan='qa_field_offload/13-field-session-interrupted'
    harness.manifests[orphan]={contract='HIST-05',digest=string.rep('a',64),saved_at=122413}
    assert(select(2,recovery())=='unresolved_photo_custody')
    assert(office(false)) -- Office correctly ignores unregistered rows.
    harness.manifests[orphan]=nil
    harness.payloads[orphan]={contract='HIST-05',payload='staged',digest=checksum('staged'),octets=6,staged_at=122413}
    assert(select(2,recovery())=='unresolved_photo_custody')
    harness.payloads[orphan]=nil
    local original_row=harness.payloads[mid]
    harness.payloads[mid]=nil
    assert(select(2,recovery())=='unresolved_photo_custody')
    harness.manifests[mid]=nil
    assert(select(2,recovery())=='unverified_recovery_inventory')
    harness.payloads[mid]=original_row;harness.manifests[mid]=manifest
    assert(select(2,recovery(function()player.account=guest end))=='recovery_scope_changed')
    player.account=account
    assert(select(2,recovery(nil,other_store))=='invalid_recovery_scope')
    -- Inject a new row after the first inventory query, but before
    -- re-discovery. The first protected evidence remains valid.
    local real_list=field_store.list_assignment
    local listed=0
    field_store.list_assignment=function(id,done)
        real_list(id,function(ok,rows)
            listed=listed+1
            if listed==1 then harness.payloads[orphan]={contract='HIST-05',payload='staged',digest=checksum('staged'),octets=6,staged_at=122413} end
            done(ok,rows)
        end)
    end
    assert(select(2,recovery())=='unresolved_photo_custody' and listed==2)
    field_store.list_assignment=real_list;harness.payloads[orphan]=nil
    assert(J.encode(assert(recovery()).protected_sample_ids)==J.encode(second.protected_sample_ids) and account.data[k]==ledger_bytes)
    -- Loss-only custody discovery never reopens ordinary Office or
    -- reconnect admission after expiry. The exact native ordinal must
    -- remain valid throughout both inventories and every row/manifest.
    local destroyed={}
    local loss_serial=3
    local confirmed=true
    GSA.story_vehicles={isConfirmedVehicleLoss=function(p,platform,vehicle)
        if p==player and platform=='car' and vehicle==destroyed and confirmed and p.account==account then
            return true,loss_serial
        end
        return false
    end}
    local function loss_recovery(vehicle,serial,change,store)
        local calls,value,why=0,nil,nil
        adapter.loss_recovery_scope(store or field_store,vehicle,serial,function(r,e)
            calls=calls+1;value,why=r,e
        end)
        if change then change() end
        harness.flush()
        assert(calls==1)
        return value,why
    end
    assignment_state.expired=true
    local lost_seed=assert(loss_recovery(destroyed,3))
    assert(J.encode(lost_seed.protected_sample_ids)==J.encode(second.protected_sample_ids))
    assert(select(2,recovery())=='invalid_recovery_scope' and select(2,office(false))=='invalid_office_scope')
    assert(adapter.inspect()==nil and account.data[k]==ledger_bytes)
    assert(select(2,loss_recovery({},3))=='invalid_recovery_scope')
    assert(select(2,loss_recovery(destroyed,2))=='invalid_recovery_scope')
    assert(select(2,loss_recovery(destroyed,3,function()confirmed=false end))=='recovery_scope_changed')
    confirmed=true
    assert(select(2,loss_recovery(destroyed,3,function()loss_serial=4 end))=='recovery_scope_changed')
    assert(select(2,loss_recovery(destroyed,4,function()player.account=guest end))=='recovery_scope_changed')
    player.account=account
    harness.payloads[orphan]={contract='HIST-05',payload='staged',digest=checksum('staged'),octets=6,staged_at=122413}
    assert(select(2,loss_recovery(destroyed,4))=='unresolved_photo_custody')
    harness.payloads[orphan]=nil
    assert(select(2,loss_recovery(destroyed,4,nil,other_store))=='invalid_recovery_scope')
    assert(J.encode(assert(loss_recovery(destroyed,4)).protected_sample_ids)==J.encode(second.protected_sample_ids))
    assert(account.data[k]==ledger_bytes and harness.payloads[mid].payload==saved_payload)
    assignment_state.expired=false
    GSA.story_vehicles=nil
    print('GSA_MTA_BUS_CONFIRMED_LOSS_INVENTORY_SCOPE_PASS 8')
    -- Per-face sequence watermarks derive from the exact protected photo
    -- IDs, not batch counts. The first two sweeps had no right/back faces.
    local fresh_seed=assert(recovery())
    local expected_next={front=4,right=3,back=3,left=4,up=4,down=4}
    assert(J.encode(fresh_seed.next_sequence)==J.encode(expected_next))
    assert(fresh_seed.last_protected_calendar_s==122411 and #fresh_seed.protected_photo_identities==22)
    local recovered=assert(GSA.bus_field_admission.from_protected_seed(owner,fresh_seed))
    assert(recovered.buffer.count()==0)
    local reopened=assert(recovered.watermarks())
    assert(reopened.last_calendar_s==122411 and reopened.last_scheduler_tick==-1 and reopened.last_physical_time_s==-1
        and reopened.pending_count==0)
    for face,sequence in pairs(expected_next) do
        assert(reopened.sensors[face].next_sequence==sequence and not reopened.sensors[face].sequence_exhausted)
    end
    local maxid='camera-360-up_9007199254740991'
    local exhausted_seed={career_id=owner.career_id,assignment_id=owner.assignment_id,protected_sample_ids={maxid},
        protected_photo_identities={{sample_id=maxid,sensor_id='camera-360-up',sequence=9007199254740991,timestamp_s=122411}},
        next_sequence={front=0,right=0,back=0,left=0,up=9007199254740992,down=0},last_protected_calendar_s=122411}
    local exhausted=assert(GSA.bus_field_admission.from_protected_seed(owner,exhausted_seed)).watermarks()
    assert(exhausted.sensors.up.sequence_exhausted and exhausted.sensors.up.next_sequence==9007199254740992
        and not exhausted.sensors.front.sequence_exhausted)
    print('GSA_MTA_BUS_ADMISSION_WATERMARKS_PASS 7')
    local wrong=J.decode(J.encode(fresh_seed),true)
    wrong.next_sequence.front=0
    assert(not GSA.bus_field_admission.from_protected_seed(owner,wrong))
    wrong=J.decode(J.encode(fresh_seed),true);wrong.last_protected_calendar_s=122410
    assert(not GSA.bus_field_admission.from_protected_seed(owner,wrong))
    wrong=J.decode(J.encode(fresh_seed),true);wrong.protected_photo_identities[1].timestamp_s=-1
    assert(not GSA.bus_field_admission.from_protected_seed(owner,wrong))
    assert(not GSA.bus_field_admission.from_protected_seed({career_id='other',assignment_id=owner.assignment_id},fresh_seed))
    for tick=251,300 do assert(Clock.step(session,tick,{accel_body_mps2={0,0,N.gravity_mps2},gyro_body_rps={0,0,0}},nil)) end
    local resumed_pose=J.decode(J.encode(newer));resumed_pose.time_s=3
    assert(select(2,recovered:admit(session,'car',resumed_pose,122410.9,180,empty_units,queues,
        function()return false end,environment))=='invalid_or_stale_field_attempt')
    assert(recovered.buffer.count()==0)
    local equal_floor=assert(GSA.bus_field_admission.from_protected_seed(owner,fresh_seed))
    local resumed_estimate=assert(Clock.at_shutter(session,3))
    assert(select(2,equal_floor:preview_committed(resumed_estimate,'car',resumed_pose,122410.9,180,empty_units,queues,
        function()error('recovered floor reached visibility')end,environment,owned))=='invalid_or_stale_field_attempt')
    local equal_projection=assert(equal_floor:preview_committed(resumed_estimate,'car',resumed_pose,122411,180,
        empty_units,queues,function()return false end,environment,owned))
    assert(equal_projection.outcomes.storage_units_used==6 and equal_floor.buffer.count()==0)
    assert(equal_floor:admit(session,'car',resumed_pose,122411,180,empty_units,queues,function()return false end,environment).sample_count==6)
    print('GSA_MTA_BUS_OWNED_REFERENCE_ATTEMPT_PASS 8')
    assert(equal_floor.buffer.pending_snapshot()[1].timestamp_s==122411)
    assert(recovered:admit(session,'car',resumed_pose,122413,180,empty_units,queues,function()return false end,environment).sample_count==6)
    local after_reconnect=recovered.buffer.pending_snapshot()
    for _,photo in ipairs(after_reconnect) do
        local face=photo.sensor_id:sub(12)
        assert(photo.sequence==expected_next[face])
        for _,id in ipairs(fresh_seed.protected_sample_ids) do assert(id~=photo.sample_id) end
    end
    assert(next.buffer.count()==0 and #adapter.inspect().protected_sample_ids==22 and account.data[k]==ledger_bytes)
    local Seeds=GSA.bus_field_admission
    local loss_floor=assert(Seeds.loss_floor(owner,recovered.watermarks(),after_reconnect))
    assert(loss_floor.last_calendar_s==122413)
    local lost=assert(recovered.buffer.inspect_pending_loss().discard_verified_loss(function()return true end))
    assert(#lost==6 and recovered.buffer.count()==0)
    local post_loss=assert(Seeds.from_protected_seed(owner,fresh_seed,loss_floor))
    local retained=post_loss.watermarks()
    assert(retained.last_calendar_s==122413 and retained.last_scheduler_tick==-1 and retained.pending_count==0)
    for face,n in pairs(expected_next) do assert(retained.sensors[face].next_sequence==n+1) end
    assert(select(2,post_loss:admit(session,'car',resumed_pose,122412,180,empty_units,queues,
        function()return false end,environment))=='invalid_or_stale_field_attempt')
    assert(post_loss:admit(session,'car',resumed_pose,122414,180,empty_units,queues,
        function()return false end,environment).sample_count==6)
    for _,photo in ipairs(post_loss.buffer.pending_snapshot()) do
        for _,id in ipairs(lost) do assert(photo.sample_id~=id) end
        assert(photo.sequence==expected_next[photo.sensor_id:sub(12)]+1)
    end
    local wrong_floor=J.decode(J.encode(loss_floor),true);wrong_floor.assignment_id='wrong'
    assert(not Seeds.from_protected_seed(owner,fresh_seed,wrong_floor))
    wrong_floor=J.decode(J.encode(loss_floor),true);wrong_floor.next_sequence.front=-1
    assert(not Seeds.from_protected_seed(owner,fresh_seed,wrong_floor))
    local wrong_photo=J.decode(J.encode(after_reconnect),true);wrong_photo[1].sensor_id='camera-360-unknown'
    local historic_marks=recovered.watermarks();historic_marks.pending_count=#wrong_photo
    assert(not Seeds.loss_floor(owner,historic_marks,wrong_photo))
    print('GSA_MTA_BUS_RETAINED_LOSS_SEQUENCE_PASS 8')

    local gaps=assert(Seeds.sequence_seed({'camera-360-front_000007','camera-360-right_000001','camera-360-front_000009'}))
    assert(gaps.front==10 and gaps.right==2 and gaps.back==0)
    assert(assert(Seeds.sequence_seed({'camera-360-up_9007199254740991'})).up==9007199254740992)
    for _,bad in ipairs({{'camera-360-front_000001','camera-360-front_000001'},
        {'camera-360-front_000002','camera-360-front_000001'},{'camera-360-front_1'},
        {'camera-360-front_0000001'},{'camera-360-unknown_000001'},{'camera-360-right_9007199254740992'},
        {id='camera-360-left_000001'}}) do assert(not Seeds.sequence_seed(bad)) end
    assert(not Seeds.sequence_seed({'camera-360-front_000001'},{{sample_id='camera-360-front_000001',sensor_id='camera-360-right',sequence=1}}))
    assert(not Seeds.sequence_seed({'camera-360-front_000001'},{{sample_id='camera-360-front_000001',sensor_id='camera-360-front',sequence=2}}))
    local ordered_ids={'camera-360-front_000000','camera-360-right_000000'}
    local ordered_rows={{sample_id=ordered_ids[1],sensor_id='camera-360-front',sequence=0,timestamp_s=20},
        {sample_id=ordered_ids[2],sensor_id='camera-360-right',sequence=0,timestamp_s=10}}
    local clocks,maximum=Seeds.recovery_watermarks(ordered_ids,ordered_rows)
    assert(clocks.front==1 and clocks.right==1 and maximum==20)
    ordered_rows[1].timestamp_s=math.huge
    assert(not Seeds.recovery_watermarks(ordered_ids,ordered_rows))
    print('GSA_MTA_BUS_RECOVERED_CALENDAR_FLOOR_PASS 7')
    print('GSA_MTA_BUS_PROTECTED_SEQUENCE_PASS 12')
    print('GSA_MTA_BUS_RECOVERY_SCOPE_PASS 10')
    print('GSA_MTA_BUS_ACCOUNT_OFFICE_GEOMETRY_PASS 5')
    account.data[k]=account.data[k]..' '
    assert(not adapter.inspect() and not adapter.register(reply.receipt))
    print('GSA_MTA_BUS_ACCOUNT_REGISTRATION_PASS 7')
    print('GSA_MTA_BUS_FIELD_ASYNC_CUSTODY_PASS 7')
end
