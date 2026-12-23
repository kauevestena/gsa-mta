-- Original city processing-recipe confirmation map and product-source order.
-- Prepared evidence only: no pixel masking, privacy approval or settlement.
local M={}
GSA.bus_photo_office_product=M
local J=GSA.codec
local function clock(v) return type(v)=='number' and v==v and v>=0 and v<math.huge end
local function id(v) return type(v)=='string' and v~='' end
local function array(t)
    if type(t)~='table' or t==J.null or t==J.empty_object then return false end
    local n=#t
    for k in pairs(t) do
        if type(k)~='number' or k%1~=0 or k<1 or k>n then return false end
    end
    for i=1,n do if t[i]==nil then return false end end
    return true
end
function M.reference(source)
    if type(source)~='table' or (source.mode~='Arcade' and source.mode~='Technical')
        or type(source.privacy_masks_applied)~='boolean' then return nil,'invalid_office_mode' end
    local recipe,why=GSA.bus_photo_office_selection.recipe(source)
    if not recipe then return nil,why end
    local eligible={}
    local index={}
    for _,batch in ipairs(source.artifacts) do index[batch.batch_id]=batch end
    local confirmed={}
    local explicit=source.mode=='Technical' and source.privacy_masks_applied
    -- Recipe batch IDs retain registration order. All protected source
    -- records supply the first confirmation map, including pruned rows.
    for _,key in ipairs(recipe.batch_ids) do
        local batch=index[key]
        if not clock(batch.start_time_s) then return nil,'invalid_acquisition_start' end
        eligible[#eligible+1]=batch
        for _,sample in ipairs(batch.samples) do
            if not array(sample.observed_features) or not array(sample.privacy_masks) then
                return nil,'missing_privacy_evidence'
            end
            local targets,seen={},{}
            local function add(target)
                if not seen[target] then seen[target]=true;targets[#targets+1]=target end
            end
            for _,feature in ipairs(sample.observed_features) do
                if type(feature)~='table' or not id(feature.target_id)
                    or type(feature.requires_privacy_review)~='boolean' then
                    return nil,'invalid_privacy_feature'
                end
                if feature.requires_privacy_review then add(feature.target_id) end
            end
            for _,mask in ipairs(sample.privacy_masks) do
                if type(mask)~='table' or not id(mask.target_id) then return nil,'invalid_privacy_mask' end
                add(mask.target_id)
            end
            if explicit and not confirmed[sample.sample_id] then confirmed[sample.sample_id]=targets end
        end
    end
    -- Original queue resolves the same requested/protected artifacts by
    -- acquisition start, not registration. Selected IDs are a set; first
    -- occurrence in that source order is the product sample.
    table.sort(eligible,function(a,b)
        return a.start_time_s<b.start_time_s or (a.start_time_s==b.start_time_s and a.batch_id<b.batch_id)
    end)
    local selected,seen,product={},{},{}
    for _,key in ipairs(recipe.selected_sample_ids) do selected[key]=true end
    for _,batch in ipairs(eligible) do
        for _,sample in ipairs(batch.samples) do
            if selected[sample.sample_id] and not seen[sample.sample_id] then
                seen[sample.sample_id]=true
                product[#product+1]={batch_id=batch.batch_id,sample_id=sample.sample_id}
            end
        end
    end
    return {status=recipe.status,batch_ids=recipe.batch_ids,selected_sample_ids=recipe.selected_sample_ids,
        confirmed_masks_by_sample_id=next(confirmed) and confirmed or J.empty_object,product_samples=product}
end
-- Readback composition with the trusted port store format. Raw records
-- must already carry observed-feature and mask evidence; missing is not
-- an empty list. This still produces a reference, not a masked product.
function M.from_prepared(rows,machine_ids,prune,mode,privacy_masks_applied,hash)
    local summaries,why=GSA.bus_photo_office_selection.inspect_prepared(rows,machine_ids,hash)
    if not summaries then return nil,why end
    return M.reference({contract_id='HIST-05',prune_rejected=prune,mode=mode,
        privacy_masks_applied=privacy_masks_applied,artifacts=summaries})
end
return M
