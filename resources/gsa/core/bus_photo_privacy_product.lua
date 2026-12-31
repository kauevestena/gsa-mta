-- Read-only privacy manifest over the original selected protected product.
-- Input artifacts must have been independently verified by the host and
-- remain detached/immutable. Process one thumbnail per scheduled callback;
-- never return source or partially masked pixels. This is not delivery.
local M={}
GSA.bus_photo_privacy_product=M
local J,Product,Privacy=GSA.codec,GSA.bus_photo_office_product,GSA.bus_photo_privacy

local function ordinal(a,b)
    for i=1,math.min(#a,#b) do
        local x,y=a:byte(i),b:byte(i)
        if x~=y then return x<y end
    end
    return #a<#b
end

function M.start(source,hash,schedule,current,done)
    if type(done)~='function' then return end
    if type(hash)~='function' or type(schedule)~='function' or type(current)~='function'
            or current()~=true then return done(false,'invalid_privacy_selection') end
    local product,why=Product.reference(source)
    if not product then return done(false,why) end
    if product.status~='ready_for_recipe' then return done(false,'upload_first') end
    local index,selected_batches={},{}
    for _,id in ipairs(product.batch_ids) do selected_batches[id]=true end
    for _,batch in ipairs(source.artifacts) do
        if selected_batches[batch.batch_id] then
            local photos={}
            for _,sample in ipairs(batch.samples) do
                if type(sample)~='table' or type(sample.sample_id)~='string' or photos[sample.sample_id] then
                    return done(false,'invalid_product_record')
                end
                photos[sample.sample_id]=sample
            end
            index[batch.batch_id]=photos
        end
    end
    local report={schema_version=1,total_sensitive_regions=0,applied_mask_count=0,
        pending_unmasked_target_ids={},before_thumbnail_sha256_by_sample_id={},after_thumbnail_sha256_by_sample_id={}}
    local mode=source.mode
    local pending,index_at,finished,queued={},1,false,false
    local function finish(ok,value)
        if finished then return end
        finished=true;done(ok,value)
    end
    local tick
    local function wake()
        if finished or queued then return end
        queued=true
        schedule(function()queued=false;tick()end)
    end
    tick=function()
        if finished then return end
        if current()~=true then return finish(false,'privacy_selection_changed') end
        local item=product.product_samples[index_at]
        if not item then
            table.sort(report.pending_unmasked_target_ids,ordinal)
            report.privacy_compliant=#report.pending_unmasked_target_ids==0
            if current()~=true then return finish(false,'privacy_selection_changed') end
            return finish(true,{product=product,privacy=report})
        end
        local sample=index[item.batch_id] and index[item.batch_id][item.sample_id]
        if not sample then return finish(false,'missing_selected_photo') end
        local confirms=product.confirmed_masks_by_sample_id[item.sample_id] or {}
        local derived,err=Privacy.derive(sample,mode,confirms,hash)
        if not derived then return finish(false,err) end
        -- Match original manifest semantics, never publish a derived
        -- byte sequence before a separate authorized product writer.
        report.before_thumbnail_sha256_by_sample_id[item.sample_id]=derived.before_sha256
        report.after_thumbnail_sha256_by_sample_id[item.sample_id]=derived.after_sha256
        for _,state in ipairs(derived.privacy_masks) do
            report.total_sensitive_regions=report.total_sensitive_regions+1
            if state.applied then report.applied_mask_count=report.applied_mask_count+1
            else
                local key=item.sample_id..':'..state.target_id
                if not pending[key] then
                    pending[key]=true
                    report.pending_unmasked_target_ids[#report.pending_unmasked_target_ids+1]=key
                end
            end
        end
        index_at=index_at+1
        wake()
    end
    wake()
end
return M
