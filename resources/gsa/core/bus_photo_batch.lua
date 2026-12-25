-- Original ordinary camera-only batch metadata. This builds a server-side
-- reference artifact; it does not invent a native camera, payload or Office result.
local M={}
GSA.bus_photo_batch=M
local J=GSA.codec
local O=GSA.bus_photo_offload

local function id(v)
    return type(v)=='string' and #v>0
end
local function stamp(v)
    return type(v)=='number' and v==v and v>=0 and v<math.huge
end
local function list(t)
    if type(t)~='table' then return false end
    local n=#t
    for k in pairs(t) do if type(k)~='number' or k%1~=0 or k<1 or k>n then return false end end
    for i=1,n do if t[i]==nil then return false end end
    return true
end

function M.metadata(source)
    if type(source)~='table' or not id(source.batch_id) or source.contract_id~='HIST-05'
        or not stamp(source.calendar_receipt_s) or not list(source.pending_photos)
        or #source.pending_photos==0 then return nil,'invalid_batch' end
    local out={schema_version=1,batch_id=source.batch_id,contract_id=source.contract_id,
        start_s=math.huge,end_s=0,storage_units=#source.pending_photos,saturated_dropped=0,
        stop_reason='None',sensor_ids={},sample_ids={},footprint_count=0,
        triangulated_feature_count=0,checkpoint_count=0,calendar_receipt_s=source.calendar_receipt_s}
    local seen={}
    for _,row in ipairs(source.pending_photos) do
        if type(row)~='table' or not id(row.sample_id) or not id(row.sensor_id) or not stamp(row.timestamp_s)
            or type(row.quality_pass)~='boolean' then return nil,'invalid_photo' end
        out.start_s=math.min(out.start_s,row.timestamp_s)
        out.end_s=math.max(out.end_s,row.timestamp_s)
        if not seen[row.sensor_id] then
            seen[row.sensor_id]=true; out.sensor_ids[#out.sensor_ids+1]=row.sensor_id
        end
        out.sample_ids[#out.sample_ids+1]=row.sample_id
    end
    return out
end

-- A reference-only prepare step. Preserve everything in the provided records,
-- not just the metadata projection. No payload is acquired here.
function M.prepare(state,source)
    local ready,why=O.preflight(state)
    if not ready then return nil,why end
    local meta,reason=M.metadata(source)
    if not meta then return nil,reason end
    if #meta.sample_ids~=#state.pending_sample_ids then return nil,'pending_mismatch' end
    local seen={}
    for i,v in ipairs(meta.sample_ids) do
        if v~=state.pending_sample_ids[i] or seen[v] then return nil,'pending_mismatch' end
        seen[v]=true
    end
    local check=O.transition(state,'NotFound')
    if not check then return nil,'invalid_offload_resources' end
    -- Receipt time is a custody event, not part of the stable artifact.
    -- A retry at another calendar time must not change its payload bytes.
    meta.calendar_receipt_s=nil
    local ok,bytes=pcall(J.encode,{metadata=meta,photos=source.pending_photos})
    if not ok then return nil,'invalid_payload' end
    return {id=meta.batch_id,contract=meta.contract_id,bytes=bytes,
        calendar_time_s=source.calendar_receipt_s}
end

-- Canonical detached bytes can be decoded without claiming receipt or
-- protection. The native recovery path independently verifies custody first
-- and uses this same metadata/identity validation.
function M.decode_payload(bytes,batch_id,contract_id,calendar_receipt_s)
    if type(bytes)~='string' then return nil,'invalid_payload' end
    local decoded,payload=pcall(J.decode,bytes,true)
    if not decoded or type(payload)~='table' or type(payload.metadata)~='table'
        or type(payload.photos)~='table' then return nil,'invalid_payload' end
    local encoded,canonical=pcall(J.encode,payload)
    if not encoded or canonical~=bytes then return nil,'noncanonical_payload' end
    local meta=M.metadata({batch_id=batch_id,contract_id=contract_id,
        calendar_receipt_s=calendar_receipt_s,pending_photos=payload.photos})
    if not meta then return nil,'invalid_metadata' end
    meta.calendar_receipt_s=nil
    if J.encode(meta)~=J.encode(payload.metadata) then return nil,'metadata_mismatch' end
    local seen={}
    for _,photo in ipairs(payload.photos) do
        if seen[photo.sample_id] then return nil,'duplicate_photo' end
        seen[photo.sample_id]=true
    end
    return payload
end

local function digest(hash,bytes)
    local ok,v=pcall(hash,bytes)
    if ok and type(v)=='string' and #v==64 and not v:find('[^0-9a-f]') then return v end
end

local function exact(row,stage,prepared,sha,hash)
    return type(row)=='table' and row.stage==stage and row.id==prepared.id and row.contract==prepared.contract
        and stamp(row.saved_at_s) and row.bytes==prepared.bytes and row.sha256==sha
        and digest(hash,row.bytes)==sha
end

local function read(method,id_arg)
    local called,ok,row=pcall(method,id_arg)
    if not called or ok~=true then return false end
    return true,row
end

-- Reference protocol using a trusted, server-scoped store. The store must
-- atomically commit both staged payload and its authoritative manifest entry.
-- Write acknowledgements cannot authorize releasing photos; exact readback can.
-- The caller needs a leased buffer before invoking this at runtime.
function M.protect(state,source,store,hash)
    local prepared,why=M.prepare(state,source)
    if not prepared then return nil,why end
    local serializable,state_before=pcall(J.encode,state)
    if not serializable then return nil,'invalid_offload_state' end
    if type(store)~='table' or type(store.read)~='function' or type(store.stage)~='function'
        or type(store.commit)~='function' or type(store.read_manifest)~='function'
        or type(hash)~='function' then return nil,'invalid_store' end
    local sha=digest(hash,prepared.bytes)
    if not sha then return nil,'hash_failed' end
    local ok,row=read(store.read,prepared.id)
    if not ok then return nil,'read_failed' end
    if row==nil then
        pcall(store.stage,{id=prepared.id,contract=prepared.contract,stage='offloading',
            bytes=prepared.bytes,sha256=sha,saved_at_s=prepared.calendar_time_s})
        ok,row=read(store.read,prepared.id)
        if not ok or not row then return nil,'stage_failed' end
    end
    local status='IdempotentNoOp'
    if not exact(row,'protected',prepared,sha,hash) then
        if not exact(row,'offloading',prepared,sha,hash) then return nil,'invalid_staged_batch' end
        pcall(store.commit,prepared.id,sha,prepared.calendar_time_s)
        ok,row=read(store.read,prepared.id)
        if not ok or not exact(row,'protected',prepared,sha,hash) then return nil,'commit_unverified' end
        status='Executed'
    end
    local manifest_ok,manifest=read(store.read_manifest,prepared.id)
    if not manifest_ok or type(manifest)~='table' or manifest.id~=prepared.id
        or manifest.contract~=prepared.contract or manifest.sha256~=sha
        or manifest.committed_at_s~=row.saved_at_s then return nil,'manifest_unverified' end
    local state_ok,state_after=pcall(J.encode,state)
    if not state_ok or state_after~=state_before then return nil,'pending_changed_during_offload' end
    local transition=assert(O.transition(state,status))
    if not transition.pending_transfer_completed then return nil,'transition_not_ready' end
    return {id=prepared.id,contract=prepared.contract,sha256=sha,
        protected_at_s=row.saved_at_s,custody_status=status,transition=transition}
end
return M
