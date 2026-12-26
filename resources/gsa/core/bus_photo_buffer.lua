-- Reference server-owned pending photo buffer for ordinary HIST-05.
-- Only trusted acquisition code supplies admitted records and vehicle capacity.
-- No user camera, command, career, vehicle-loss or campaign transition here.
local B={}
GSA.bus_photo_buffer=B
local J=GSA.codec
local function id(v)
    return type(v)=='string' and #v>0 and #v<=96 and not not v:match('^[%w_-]+$')
end
local function stamp(v)
    return type(v)=='number' and v==v and v>=0 and v<math.huge
end
local function copy_data(v,active)
    -- Preserve data-only codec sentinels. A JSON roundtrip would turn
    -- an empty object into an empty array in this compact codec.
    if v==J.null or v==J.empty_object or type(v)~='table' then return v end
    if active[v] then error('cyclic photo record') end
    active[v]=true
    local result={}
    for k,value in pairs(v) do result[k]=copy_data(value,active) end
    active[v]=nil
    return result
end
local function clone(v)
    local ok,out=pcall(copy_data,v,{})
    if not ok then return nil end
    local valid=pcall(J.encode,out)
    if valid then return out end
end

function B.new()
    local pending,seen={},{}
    local active,unresolved=nil,nil
    local revision={}
    local function snapshot()
        return clone(pending)
    end
    local function ids()
        local out={}
        for i,record in ipairs(pending) do out[i]=record.sample_id end
        return out
    end
    local function append_group(records,free_vehicle_units)
        if active then return nil,'offloading' end
        if unresolved then return nil,'resolve_prior_offload' end
        if not stamp(free_vehicle_units) or free_vehicle_units%1~=0 then return nil,'invalid_capacity' end
        if type(records)~='table' or #records<1 or #records>6 then return nil,'invalid_photo_group' end
        for k in pairs(records) do if type(k)~='number' or k%1~=0 or k<1 or k>#records then return nil,'invalid_photo_group' end end
        if free_vehicle_units<#records then return nil,'capacity' end
        local next_records,group_seen={},{}
        for i=1,#records do
            local record=records[i]
            if type(record)~='table' or not id(record.sample_id) or not id(record.sensor_id)
                or not stamp(record.timestamp_s) or type(record.quality_pass)~='boolean' then
                return nil,'invalid_photo'
            end
            if seen[record.sample_id] or group_seen[record.sample_id] then return nil,'duplicate_photo' end
            local raw=clone(record)
            if not raw then return nil,'invalid_photo_payload' end
            next_records[i]=raw
            group_seen[record.sample_id]=true
        end
        -- No callback/yield, input mutation or partial group admission.
        for _,raw in ipairs(next_records) do
            pending[#pending+1]=raw
            seen[raw.sample_id]=true
        end
        revision={}
        return #next_records
    end
    return {
        count=function() return #pending end,
        pending_snapshot=snapshot,
        pending_ids=ids,
        latest_timestamp=function()
            local latest
            for _,record in ipairs(pending) do
                latest=latest and math.max(latest,record.timestamp_s) or record.timestamp_s
            end
            return latest
        end,
        append=function(_,record,free_vehicle_units)
            if record==nil then record=false end
            return append_group({record},free_vehicle_units)
        end,
        append_group=function(_,records,free_vehicle_units)
            return append_group(records,free_vehicle_units)
        end,
        -- Read-only custody preflight for a confirmed loss coordinator.
        -- An in-flight or disputed offload must be reconciled first. The
        -- witness expires on every successful buffer transition, including
        -- a lease that later leaves the same visible count.
        inspect_pending_loss=function()
            if active then return nil,'offloading' end
            if unresolved then return nil,'resolve_prior_offload' end
            local generation=revision
            local captured=snapshot()
            if not captured then return nil,'invalid_photo_payload' end
            local function current()
                return revision==generation and not active and not unresolved
            end
            return {
                count=#captured,current=current,
                snapshot=function()
                    if not current() then return nil,'stale_loss_witness' end
                    return clone(captured)
                end,
                -- Trusted host only: discard exactly this pending revision
                -- after synchronous, independent custody/loss confirmation.
                -- The seen-ID roster survives so lost captures cannot reuse
                -- a photo identity. This does not mutate protected storage.
                discard_verified_loss=function(confirm)
                    if not current() then return nil,'stale_loss_witness' end
                    if type(confirm)~='function' then return nil,'unverified_loss' end
                    local ok,verified=pcall(confirm)
                    if not current() then return nil,'stale_loss_witness' end
                    if not ok or verified~=true then return nil,'unverified_loss' end
                    local lost=ids()
                    pending={}
                    revision={}
                    return lost
                end
            }
        end,
        lease_pending=function(_,batch_id)
            if not id(batch_id) then return nil,'invalid_transfer' end
            if active then return nil,'offloading' end
            if unresolved and unresolved~=batch_id then return nil,'resolve_prior_offload' end
            if #pending==0 then return nil,'empty' end
            local token={}
            active=token
            revision={}
            local function current() return active==token end
            local count=#pending
            local immutable_ids=ids()
            return {
                id=batch_id,count=count,current=current,
                inputs=function(server_state,calendar_receipt_s)
                    if not current() or type(server_state)~='table' or not stamp(calendar_receipt_s) then return nil end
                    local state=clone(server_state)
                    if not state then return nil end
                    -- The buffer owns this identity list, not the caller.
                    state.pending_sample_ids=ids()
                    return state,{batch_id=batch_id,contract_id='HIST-05',calendar_receipt_s=calendar_receipt_s,
                        pending_photos=snapshot()}
                end,
                pause=function()
                    if not current() then return false end
                    active,unresolved=nil,batch_id
                    revision={}
                    return true
                end,
                -- Only an authoritative server coordinator can confirm the
                -- separate campaign registration. A mere custody or upload
                -- receipt does not authorize releasing the pending buffer.
                release_verified=function(receipt,campaign_confirm)
                    if not current() then return nil,'stale_lease' end
                    if type(receipt)~='table' or receipt.id~=batch_id or receipt.contract~='HIST-05'
                        or type(receipt.sha256)~='string' or #receipt.sha256~=64 or receipt.sha256:find('[^0-9a-f]')
                        or not stamp(receipt.protected_at_s) or type(receipt.transition)~='table'
                        or receipt.transition.pending_transfer_completed~=true
                        or type(receipt.transition.pending_sample_ids)~='table'
                        or #receipt.transition.pending_sample_ids~=0 or receipt.transition.storage_units_used~=0
                        or type(receipt.transition.protected_sample_ids)~='table' or
                        #receipt.transition.protected_sample_ids<count or type(campaign_confirm)~='function' then
                        return nil,'invalid_receipt'
                    end
                    local protected=receipt.transition.protected_sample_ids
                    for i,key in ipairs(immutable_ids) do
                        if protected[#protected-count+i]~=key then return nil,'receipt_mismatch' end
                    end
                    local checked,registered=pcall(campaign_confirm,receipt)
                    if not checked or registered~=true then return nil,'campaign_unverified' end
                    if not current() then return nil,'stale_lease' end
                    active,unresolved,pending=nil,nil,{}
                    revision={}
                    return count
                end
            }
        end
    }
end
return B
