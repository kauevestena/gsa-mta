-- Original ordinary HIST-05 processing-recipe selection before QC.
-- Reference snapshot only; not an Office verdict or campaign delivery.
local M={}
GSA.bus_photo_office_selection=M
local J=GSA.codec
local stages={Buffered=true,Offloading=true,Protected=true,Lost=true}
local function clock(v) return type(v)=='number' and v==v and v>=0 and v<math.huge end
local function id(v)return type(v)=='string' and v~='' end
local function array(t)
    if type(t)~='table' or t==J.null or t==J.empty_object then return false end
    local n=#t
    for k in pairs(t) do
        if type(k)~='number' or k%1~=0 or k<1 or k>n then return false end
    end
    for i=1,n do if t[i]==nil then return false end end
    return true
end
-- The original selection rule, independent of custody. Callers must
-- supply the already-determined ordered samples. This constructs no
-- protection record and never deletes, edits, or ranks an observation.
function M.select_sample_ids(samples,prune_rejected)
    if not array(samples) or type(prune_rejected)~='boolean' then
        return nil,'invalid_photo_selection'
    end
    local any_passed=false
    for _,row in ipairs(samples) do
        if type(row)~='table' or not id(row.sample_id) or type(row.quality_pass)~='boolean' then
            return nil,'invalid_photo'
        end
        any_passed=any_passed or row.quality_pass
    end
    local selected,chosen={},{}
    for _,row in ipairs(samples) do
        if (not prune_rejected or not any_passed or row.quality_pass) and not chosen[row.sample_id] then
            chosen[row.sample_id]=true
            selected[#selected+1]=row.sample_id
        end
    end
    return selected,nil,prune_rejected and any_passed
end
function M.recipe(source)
    if type(source)~='table' or source.contract_id~='HIST-05' or type(source.prune_rejected)~='boolean'
        or not array(source.artifacts) then return nil,'invalid_office_snapshot' end
    local eligible,seen={},{}
    for _,batch in ipairs(source.artifacts) do
        if type(batch)~='table' or not id(batch.batch_id) or seen[batch.batch_id]
            or not clock(batch.registered_at_s) or not stages[batch.stage] or not id(batch.contract_id)
            or type(batch.manifest_member)~='boolean' or type(batch.machine_protected)~='boolean'
            or not array(batch.samples) then return nil,'invalid_artifact' end
        seen[batch.batch_id]=true
        if batch.stage=='Protected' and batch.contract_id==source.contract_id and batch.manifest_member
            and batch.machine_protected then eligible[#eligible+1]=batch end
    end
    table.sort(eligible,function(a,b)
        return a.registered_at_s<b.registered_at_s or
            (a.registered_at_s==b.registered_at_s and a.batch_id<b.batch_id)
    end)
    local samples,batches={},{}
    for _,batch in ipairs(eligible) do
        batches[#batches+1]=batch.batch_id
        for _,row in ipairs(batch.samples) do samples[#samples+1]=row end
    end
    local selected,why=M.select_sample_ids(samples,source.prune_rejected)
    if not selected then return nil,why end
    return {status=#samples==0 and 'upload_first' or 'ready_for_recipe',
        batch_ids=batches,selected_sample_ids=selected}
end

-- Compose the original Office selection with the exact recovered payload
-- from the port's own native store. Caller must supply authoritative,
-- server-side machine protection IDs and independent readback rows/manifests.
-- No client receipt, QC, mask, or settlement is fabricated.
function M.inspect_prepared(rows,machine_ids,hash)
    if not array(rows) or not array(machine_ids) or type(hash)~='function' then
        return nil,'invalid_office_snapshot' end
    local machine={}
    for _,key in ipairs(machine_ids) do
        if not id(key) then return nil,'invalid_machine_batch_id' end
        machine[key]=true
    end
    local summaries,seen={},{}
    for _,item in ipairs(rows) do
        if type(item)~='table' or type(item.row)~='table' or not id(item.row.id)
            or not clock(item.row.registered_at_s) or seen[item.row.id] then return nil,'invalid_artifact' end
        seen[item.row.id]=true
        if machine[item.row.id] and item.row.stage=='protected' and item.row.contract=='HIST-05' then
            local replay,why=GSA.bus_photo_recovery.reopen_prepared(item.row,item.manifest,hash)
            if not replay or replay.stage~='Protected' then return nil,why or 'invalid_protected_artifact' end
            local start=math.huge
            for _,photo in ipairs(replay.photos) do start=math.min(start,photo.timestamp_s) end
            summaries[#summaries+1]={batch_id=replay.id,registered_at_s=item.row.registered_at_s,start_time_s=start,
                stage='Protected',contract_id=replay.contract,manifest_member=true,machine_protected=true,
                samples=replay.photos}
        end
    end
    return summaries
end

function M.from_prepared(rows,machine_ids,prune,hash)
    if type(prune)~='boolean' then return nil,'invalid_office_snapshot' end
    local summaries,why=M.inspect_prepared(rows,machine_ids,hash)
    if not summaries then return nil,why end
    return M.recipe({contract_id='HIST-05',prune_rejected=prune,artifacts=summaries})
end
return M
