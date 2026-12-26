-- Trusted host seam: recorded modeled navigation and scheduler observations
-- to an owned pending buffer. No native camera, account, store or settlement.
local M={}
GSA.bus_field_admission=M
local faces={'front','right','back','left','up','down'}
local max_sequence=9007199254740991
local function whole(n)return type(n)=='number' and n>=0 and n<=max_sequence and n%1==0 end
-- Canonical recorded face identity. The decimal formatter is identical
-- to the packet author, including six-digit padding and exact integer
-- ceiling. Gaps are allowed after lost observations; backwards or repeated
-- ordinals are not. An exhausted sensor is never wrapped back to zero.
local function face_sequence(id)
    if type(id)~='string' then return nil end
    local face,digits=id:match('^camera%-360%-(%l+)_(%d+)$')
    if not face or #digits<6 or #digits>16 then return nil end
    local found=false
    for _,known in ipairs(faces) do if known==face then found=true;break end end
    local n=tonumber(digits)
    if not found or not whole(n) or string.format('%06.0f',n)~=digits then return nil end
    return face,n
end
local function array(v)
    local J=GSA.codec
    if type(v)~='table' or v==J.null or v==J.empty_object then return false end
    for k in pairs(v) do if not whole(k) or k<1 or k>#v then return false end end
    for i=1,#v do if v[i]==nil then return false end end
    return true
end
function M.sequence_seed(ids,identities)
    if not array(ids) or (identities~=nil and (not array(identities) or #ids~=#identities)) then return nil end
    local next_sequence={}
    for _,face in ipairs(faces) do next_sequence[face]=0 end
    for i,id in ipairs(ids) do
        local face,n=face_sequence(id)
        if not face or n<next_sequence[face] then return nil end
        if identities then
            local row=identities[i]
            if type(row)~='table' or row.sample_id~=id or row.sensor_id~='camera-360-'..face or row.sequence~=n then return nil end
        end
        next_sequence[face]=n+1
    end
    return next_sequence
end
-- Both sequence and absolute-calendar floors come from the exact verified
-- protected photo identities, not receipt time or registration order.
function M.recovery_watermarks(ids,identities)
    if not array(identities) then return nil end
    local sequences=M.sequence_seed(ids,identities)
    if not sequences then return nil end
    local calendar=-1
    for _,row in ipairs(identities) do
        local stamp=row.timestamp_s
        if type(stamp)~='number' or stamp~=stamp or stamp<0 or stamp==math.huge then return nil end
        calendar=math.max(calendar,stamp)
    end
    return sequences,calendar
end
-- A verified loss must not make the original per-sensor ordinal reusable
-- when an empty field lease is later released. Retain only scalar floors,
-- not lost images or a fabricated manifest. The host owns the lifetime.
local function floor_value(n)
    return type(n)=='number' and n>=0 and n<=max_sequence+1 and n%1==0
end
local function calendar_value(n)
    return type(n)=='number' and n==n and (n==-1 or n>=0) and n<math.huge
end
function M.loss_floor(owner,marks,photos)
    if type(owner)~='table' or type(marks)~='table' or marks.source~='owned_field_admission_watermarks'
        or not array(photos) or marks.pending_count~=#photos or not calendar_value(marks.last_calendar_s)
        or type(marks.sensors)~='table' then return nil end
    local ids={}
    local calendar=marks.last_calendar_s
    for i,photo in ipairs(photos) do
        if type(photo)~='table' then return nil end
        local face,n=face_sequence(photo.sample_id)
        if not face or photo.sensor_id~='camera-360-'..face
            or (photo.sequence~=nil and photo.sequence~=n)
            or not calendar_value(photo.timestamp_s) or photo.timestamp_s<0 then return nil end
        ids[i]=photo.sample_id
        calendar=math.max(calendar,photo.timestamp_s)
    end
    local sequences=M.sequence_seed(ids)
    if not sequences then return nil end
    for _,face in ipairs(faces) do
        local row=marks.sensors[face]
        if type(row)~='table' or not floor_value(row.next_sequence) then return nil end
        sequences[face]=math.max(sequences[face],row.next_sequence)
    end
    for face in pairs(marks.sensors) do if sequences[face]==nil then return nil end end
    return {career_id=owner.career_id,assignment_id=owner.assignment_id,
        next_sequence=sequences,last_calendar_s=calendar}
end
-- Bind the owned session to a trusted server host for this transfer.
-- The host supplies its current identity/contract snapshot, scoped native
-- store, hash and independently verifiable campaign-registration callback.
-- This never calls a client event or guesses that custody equals registration.
local function key(s)return type(s)=='string' and #s>=1 and #s<=96 and not not s:match('^[%w_-]+$') end
local function transfer(buffer,owner,batch_id,calendar_s,host,done)
    if type(done)~='function' then return false end
    local finished=false
    local lease
    local function finish(result,why)
        if finished then return end
        finished=true
        if not result and lease and lease.current() then lease.pause() end
        done(result,why)
    end
    if not owner or not key(batch_id)
        or type(host)~='table' or type(host.snapshot)~='function' or type(host.valid)~='function' or type(host.owner)~='function'
        or type(host.register)~='function' or type(host.store)~='table' or type(host.store.career_scope)~='function' or type(host.hash)~='function' then
        return finish(nil,'invalid_field_host')
    end
    -- A length prefix prevents ambiguous assignment/batch namespaces.
    batch_id=tostring(#owner.assignment_id)..'-'..owner.assignment_id..'-'..batch_id
    if not key(batch_id) then return finish(nil,'invalid_field_batch_id') end
    local J=GSA.codec
    local store=host.store
    local function snapshot()
        if host.store~=store then return nil end
        local read_owner,current=pcall(host.owner)
        local read_store,career=pcall(store.career_scope)
        if not read_owner or type(current)~='table' or current.career_id~=owner.career_id
            or current.assignment_id~=owner.assignment_id or not read_store or career~=owner.career_id then return nil end
        local ok,valid=pcall(host.valid)
        if not ok or valid~=true then return nil end
        local read,state=pcall(host.snapshot)
        if not read or type(state)~='table' or state.storage_units_used~=buffer.count() then return nil end
        local encoded,raw=pcall(J.encode,state)
        if not encoded then return nil end
        local decoded,value=pcall(J.decode,raw,true)
        if not decoded or type(value)~='table' then return nil end
        value.pending_sample_ids=buffer.pending_ids()
        return value,J.encode(value)
    end
    local state,canonical=snapshot()
    if not state then return finish(nil,'field_host_changed') end
    local ready,why=GSA.bus_photo_offload.preflight(state)
    if not ready then return finish(nil,why) end
    if not GSA.bus_photo_offload.transition(state,'NotFound') then return finish(nil,'invalid_offload_resources') end
    -- Here reference packets use absolute calendar seconds for their
    -- timestamps. Check the lease's latest actual pending acquisition,
    -- not the independent physical sensor clock or a generic batch rule.
    if type(calendar_s)~='number' or calendar_s~=calendar_s or calendar_s<0 or calendar_s==math.huge then
        return finish(nil,'invalid_field_transfer_calendar')
    end
    local capture_floor=buffer.latest_timestamp()
    if capture_floor and calendar_s<capture_floor then return finish(nil,'field_transfer_precedes_capture') end
    lease,why=buffer:lease_pending(batch_id)
    if not lease then return finish(nil,why) end
    local leased,source=lease.inputs(state,calendar_s)
    if not leased then return finish(nil,'invalid_field_transfer') end
    local function valid()
        if not lease.current() then return false end
        local _,current=snapshot()
        return current~=nil and current==canonical
    end
    local called,started=pcall(GSA.bus_photo_async.protect,leased,source,store,host.hash,valid,function(receipt,err)
        if finished then return end
        if not receipt then return finish(nil,err) end
        if not valid() then return finish(nil,'field_host_changed') end
        -- A matching old receipt can still contain an impossible calendar.
        -- Hold its lease for reconciliation; do not rewrite or register it.
        if capture_floor and receipt.protected_at_s<capture_floor then
            return finish(nil,'field_receipt_precedes_capture')
        end
        local count,reason=lease.release_verified(receipt,function(exact)
            -- The host must actually register the exact verified receipt
            -- and return the exact identity from authoritative readback. Never infer it
            -- from the photo store acknowledgement.
            local encoded=J.encode(exact)
            local ok,confirmed=pcall(host.register,J.decode(encoded,true))
            -- Do not accept a bare success flag or another batch's receipt.
            return ok and type(confirmed)=='table' and confirmed.id==exact.id
                and confirmed.contract==exact.contract and confirmed.sha256==exact.sha256
                and confirmed.protected_at_s==exact.protected_at_s
                and type(confirmed.protected_sample_ids)=='table'
                and J.encode(confirmed.protected_sample_ids)==J.encode(exact.transition.protected_sample_ids)
        end)
        if not count then return finish(nil,reason) end
        finish({receipt=receipt,released_count=count})
    end)
    if not called or (not started and not finished) then finish(nil,'field_transfer_failed') end
    return called and started==true
end

local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function finite_vector(v,n)
    if not array(v) or #v~=n then return false end
    for _,x in ipairs(v) do if not finite(x) then return false end end
    return true
end
local function valid_committed(estimate,time)
    return type(estimate)=='table' and finite(estimate.time_s) and estimate.time_s==time
        and finite_vector(estimate.position_enu_m,3) and finite_vector(estimate.body_to_map_xyzw,4)
        and finite(estimate.position_sigma_m) and estimate.position_sigma_m>=0
        and finite(estimate.last_gnss_age_s) and estimate.last_gnss_age_s>=0
end

local function new_session(owner,next_sequence,calendar_floor)
    if owner~=nil then
        if type(owner)~='table' or not key(owner.career_id) or not key(owner.assignment_id) then return nil end
        owner={career_id=owner.career_id,assignment_id=owner.assignment_id}
    end
    local buffer=GSA.bus_photo_buffer.new()
    local last_tick,last_time,last_calendar=-1,-1,calendar_floor or -1
    local admitting=false
    local function still_owned(guard)
        local ok,value=pcall(guard)
        return ok and value==true
    end
    local function checked_attempt(navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment,committed,guard)
        if not whole(tick) or tick<=last_tick or type(physical)~='table'
            or type(physical.time_s)~='number' or physical.time_s~=physical.time_s
            or physical.time_s==math.huge or physical.time_s<=last_time
            or type(calendar_s)~='number' or calendar_s~=calendar_s or calendar_s<0 or calendar_s==math.huge
            or calendar_s<last_calendar
            or type(resources)~='table' or not whole(resources.used_storage_units)
            or resources.used_storage_units<buffer.count() or type(queues)~='table' then
            return nil,'invalid_or_stale_field_attempt'
        end
        -- Snapshot the validated scalar budget and epoch before invoking
        -- the ownership or visibility callbacks. These callbacks can
        -- modify their caller's tables, but not this admission's inputs.
        local function copy_vector(v)
            if type(v)~='table' then return v end
            local out={};for k,x in pairs(v) do out[k]=x end;return out
        end
        physical={time_s=physical.time_s,position_enu_m=copy_vector(physical.position_enu_m),
            velocity_enu_mps=copy_vector(physical.velocity_enu_mps),
            body_to_map_xyzw=copy_vector(physical.body_to_map_xyzw)}
        resources={used_storage_units=resources.used_storage_units,
            remaining_autonomy_s=resources.remaining_autonomy_s,gimbalina_fled=resources.gimbalina_fled}
        local input={physical_time_s=physical.time_s,used_storage_units=resources.used_storage_units}
        local states={}
        for _,id in ipairs(faces) do
            if not whole(queues[id]) then return nil,'invalid_sensor_queue' end
            states[id]={pending_queue_count=queues[id],sequence_exhausted=next_sequence[id]>max_sequence}
        end
        for id in pairs(queues) do if not states[id] then return nil,'invalid_sensor_queue' end end
        local attempt,why
        if committed then
            if type(guard)~='function' or not still_owned(guard) then return nil,'field_host_changed' end
            -- Only the trusted host's detached epoch may enter this
            -- path. A nonmatching timestamp is not an estimate for
            -- this shutter, even if the coordinates are plausible.
            if navigation~=nil and not valid_committed(navigation,physical.time_s) then
                return nil,'invalid_committed_reference_epoch'
            end
            attempt,why=GSA.bus_observation_clock._reference_attempt_from_estimate(platform,physical,navigation,
                calendar_s%86400,tick,resources,states,occluded,environment)
        else
            attempt,why=GSA.bus_observation_clock.reference_attempt(navigation,platform,physical,calendar_s%86400,
                tick,resources,states,occluded,environment)
        end
        return attempt,why,input
    end
    local function admit(navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment,committed,guard)
        local attempt,why,input=checked_attempt(navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment,committed,guard)
        if not attempt then return nil,why end
        local rows,reason=GSA.bus_reference_packet.prepare(attempt,calendar_s,next_sequence)
        if not rows then return nil,reason end
        if #rows~=attempt.outcomes.storage_units_used then return nil,'capture_packet_count_mismatch' end
        -- Visibility/quality preparation can invoke external server callbacks.
        -- The lease must still be valid immediately before any mutation.
        if committed and not still_owned(guard) then return nil,'field_host_changed' end
        if #rows>0 then
            -- Original preflight already checked six free units; actual
            -- occupied units are the successfully admitted faces only.
            local count,err=buffer:append_group(rows,6)
            if not count then return nil,err end
            for _,face in ipairs(attempt.outcomes.captured_face_ids) do
                next_sequence[face]=next_sequence[face]+1
            end
        end
        -- Calendar is independent of physical time and may remain equal
        -- across sensor epochs, but cannot run backward in this session.
        last_tick,last_time,last_calendar=tick,input.physical_time_s,calendar_s
        return {source='original_reference_simulation',outcomes=attempt.outcomes,
            sample_count=#rows,storage_units_used=input.used_storage_units+#rows}
    end
    local function preview(navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment,guard)
        local attempt,why=checked_attempt(navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment,true,guard)
        if not attempt then return nil,why end
        if not still_owned(guard) then return nil,'field_host_changed' end
        -- The same cursor/sequence/storage gate as admission, without
        -- constructing photo packets, allocating identities or mutating.
        return attempt
    end
    local function guarded(operation,...)
        if admitting then return nil,'field_admission_busy' end
        admitting=true
        local ok,result,reason=pcall(operation,...)
        admitting=false
        if not ok then return nil,'field_admission_failed' end
        return result,reason
    end
    -- Detached private status only. A future trusted host may derive its
    -- actual capture sequence gates from this coordinator, never from
    -- arbitrary prepared preview states. Native camera queues/autonomy
    -- are independent and are intentionally absent.
    local function watermarks()
        if admitting then return nil,'field_admission_busy' end
        local sensors={}
        for _,face in ipairs(faces) do
            sensors[face]={next_sequence=next_sequence[face],sequence_exhausted=next_sequence[face]>max_sequence}
        end
        return {source='owned_field_admission_watermarks',pending_count=buffer.count(),
            last_scheduler_tick=last_tick,last_physical_time_s=last_time,last_calendar_s=last_calendar,sensors=sensors}
    end
    return {
        buffer=buffer,watermarks=watermarks,
        offload=function(_,batch_id,calendar_s,host,done)
            if admitting then
                if type(done)=='function' then done(nil,'field_admission_busy') end
                return false
            end
            return transfer(buffer,owner,batch_id,calendar_s,host,done)
        end,
        admit=function(_,navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment)
            return guarded(admit,navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment,false)
        end,
        -- Trusted server-side seam for a previously committed modeled
        -- pose/estimate pair. Not a client endpoint or native acquisition.
        preview_committed=function(_,estimate,platform,physical,calendar_s,tick,resources,queues,occluded,environment,guard)
            return guarded(preview,estimate,platform,physical,calendar_s,tick,resources,queues,occluded,environment,guard)
        end,
        admit_committed=function(_,estimate,platform,physical,calendar_s,tick,resources,queues,occluded,environment,guard)
            return guarded(admit,estimate,platform,physical,calendar_s,tick,resources,queues,occluded,environment,true,guard)
        end,
    }
end
function M.new(owner)
    return new_session(owner,M.sequence_seed({}))
end
-- Only a server host holding the exclusive assignment buffer may consume
-- the verified recovery result. This fresh modeled coordinator cannot
-- recover lost/unpersisted photos, revoke another session or start gameplay.
-- It does not clear an existing buffer or authorize native collection.
function M.from_protected_seed(owner,seed,retained)
    if type(owner)~='table' or type(seed)~='table' or owner.career_id~=seed.career_id
        or owner.assignment_id~=seed.assignment_id or type(seed.next_sequence)~='table' then return nil end
    local next_sequence,calendar_floor=M.recovery_watermarks(seed.protected_sample_ids,seed.protected_photo_identities)
    if not next_sequence or seed.last_protected_calendar_s~=calendar_floor then return nil end
    for _,face in ipairs(faces) do if seed.next_sequence[face]~=next_sequence[face] then return nil end end
    for face in pairs(seed.next_sequence) do if next_sequence[face]==nil then return nil end end
    if retained~=nil then
        if type(retained)~='table' or retained.career_id~=owner.career_id or retained.assignment_id~=owner.assignment_id
            or type(retained.next_sequence)~='table' or not calendar_value(retained.last_calendar_s) then return nil end
        for _,face in ipairs(faces) do
            local n=retained.next_sequence[face]
            if not floor_value(n) then return nil end
            next_sequence[face]=math.max(next_sequence[face],n)
        end
        for face in pairs(retained.next_sequence) do if next_sequence[face]==nil then return nil end end
        calendar_floor=math.max(calendar_floor,retained.last_calendar_s)
    end
    return new_session(owner,next_sequence,calendar_floor)
end
return M
