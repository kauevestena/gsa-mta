-- Source-derived ordinary photo recovery/vehicle-loss projection.
-- This operates on an isolated, prepared snapshot, not a live career or vehicle.
local M={}
GSA.bus_photo_recovery=M
local J=GSA.codec
local function present(v) return v~=nil and v~=J.null end
local function clock(v) return type(v)=='number' and v==v and v>=0 and v<math.huge end
local function optional_clock(v) return not present(v) or clock(v) end
local function hex(v) return type(v)=='string' and #v==64 and not v:find('[^0-9a-f]') end
local function digest(hash,bytes)
    local ok,value=pcall(hash,bytes)
    if ok and hex(value) then return value end
end
local stages={Buffered=true,Offloading=true,Protected=true,Lost=true}

function M.project(source,hash)
    if type(source)~='table' or type(source.entry)~='table' or type(hash)~='function'
        or not clock(source.event_time_s) then return nil,'invalid_snapshot' end
    local e,m=source.entry,source.manifest
    if type(e.id)~='string' or e.id=='' or e.contract~='HIST-05' or not stages[e.stage]
        or type(e.payload_text)~='string' or not hex(e.payload_sha256)
        or not optional_clock(e.protected_at_s) or not optional_clock(e.offload_started_s)
        or not optional_clock(e.lost_at_s) then return nil,'invalid_snapshot' end
    local manifest=present(m)
    if manifest and (type(m)~='table' or m.id~=e.id or m.contract~=e.contract
        or not hex(m.sha256) or not clock(m.committed_at_s)) then return nil,'invalid_manifest' end
    local retained=manifest
    local stage=e.stage
    local protected_at=present(e.protected_at_s) and e.protected_at_s or J.null
    local started=present(e.offload_started_s) and e.offload_started_s or J.null
    local lost_at=present(e.lost_at_s) and e.lost_at_s or J.null
    local staged=present(e.staged_chunk_text)
    local lost_count=0
    if source.action=='recover' then
        retained=false
        if manifest and m.sha256==e.payload_sha256 then
            local actual=digest(hash,e.payload_text)
            if not actual then return nil,'hash_failed' end
            retained=actual==e.payload_sha256
        end
        staged=false
        if retained then
            stage='Protected'
            if not present(protected_at) then protected_at=m.committed_at_s end
        elseif stage~='Lost' then
            stage,protected_at,started='Buffered',J.null,J.null
        end
    elseif source.action=='vehicle_loss' then
        if (stage=='Buffered' or stage=='Offloading') and not retained then
            stage,lost_at,staged,lost_count='Lost',source.event_time_s,false,1
        end
    else return nil,'invalid_action' end
    return {stage=stage,manifest_retained=not not retained,protected_at_s=protected_at,
        offload_started_s=started,lost_at_s=lost_at,staged_chunk_present=staged,lost_count=lost_count}
end

-- Reopen a reference artifact from the port's actual SQLite store format.
-- The manifest remains separate; this is not a live career registration,
-- clearing a vehicle buffer, or converting to the original C# wire schema.
function M.reopen_prepared(row,manifest,hash)
    if type(row)~='table' or row.contract~='HIST-05' or type(row.id)~='string' or row.id==''
        or (row.stage~='offloading' and row.stage~='protected') or not clock(row.saved_at_s)
        or type(row.bytes)~='string' or not hex(row.sha256) or type(hash)~='function'
        or digest(hash,row.bytes)~=row.sha256 then return nil,'corrupt_payload' end
    -- A canonical serialized empty object must stay {}, not become [].
    local decoded,payload=pcall(J.decode,row.bytes,true)
    if not decoded or type(payload)~='table' or type(payload.metadata)~='table'
        or type(payload.photos)~='table' then return nil,'invalid_payload' end
    local encoded,canonical=pcall(J.encode,payload)
    if not encoded or canonical~=row.bytes then return nil,'noncanonical_payload' end
    local meta=GSA.bus_photo_batch.metadata({batch_id=row.id,contract_id=row.contract,
        calendar_receipt_s=row.saved_at_s,pending_photos=payload.photos})
    if not meta then return nil,'invalid_metadata' end
    meta.calendar_receipt_s=nil
    if J.encode(meta)~=J.encode(payload.metadata) then return nil,'metadata_mismatch' end
    local seen={}
    for _,photo in ipairs(payload.photos) do
        if seen[photo.sample_id] then return nil,'duplicate_photo' end
        seen[photo.sample_id]=true
    end
    local projection,why=M.project({action='recover',event_time_s=row.saved_at_s,entry={
        id=row.id,contract=row.contract,stage=row.stage=='protected' and 'Protected' or 'Offloading',
        payload_text=row.bytes,payload_sha256=row.sha256,protected_at_s=row.stage=='protected' and row.saved_at_s or nil,
        offload_started_s=row.stage=='offloading' and row.saved_at_s or nil},manifest=manifest},hash)
    if not projection then return nil,why end
    if projection.stage=='Protected' then
        return {id=row.id,contract=row.contract,stage='Protected',sha256=row.sha256,
            protected_at_s=projection.protected_at_s,photos=payload.photos}
    end
    -- An uncommitted row may only be retried under its old identity.
    -- The caller must independently reconcile a disputed manifest before
    -- attempting to use a conflicting batch ID or expose it to the Office.
    return {id=row.id,contract=row.contract,stage='Buffered',sha256=row.sha256,
        resume_same_id=true,requires_reconciliation=present(manifest),photos=payload.photos}
end
return M
