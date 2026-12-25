-- The original city Bus Corridor fraction on verified protected reference
-- records, after recipe selection and product-source ordering. No real
-- camera, redaction, format/triangulation verdict or settlement.
local M={}
GSA.bus_photo_office_scope=M
function M.from_prepared(rows,machine_ids,prune,mode,privacy_masks_applied,hash)
    local artifacts,why=GSA.bus_photo_office_selection.inspect_prepared(rows,machine_ids,hash)
    if not artifacts then return nil,why end
    local product,err=GSA.bus_photo_office_product.reference({contract_id='HIST-05',
        prune_rejected=prune,mode=mode,privacy_masks_applied=privacy_masks_applied,artifacts=artifacts})
    if not product then return nil,err end
    if product.status~='ready_for_recipe' then return nil,'upload_first' end
    local batches={}
    for _,batch in ipairs(artifacts) do
        local photos={}
        for _,sample in ipairs(batch.samples) do photos[sample.sample_id]=sample end
        batches[batch.batch_id]=photos
    end
    local selected,faces={},{}
    for _,source in ipairs(product.product_samples) do
        local batch=batches[source.batch_id]
        local sample=batch and batch[source.sample_id]
        if not sample then return nil,'missing_selected_photo' end
        -- Canonical protected record validation established finite absolute
        -- calendar time, explicit sensor and capture-quality flag. The
        -- original BusSurveyCorridor reduces calendar seconds to day time.
        local observed={}
        for _,feature in ipairs(sample.observed_features) do observed[#observed+1]=feature.target_id end
        selected[#selected+1]=sample.sample_id
        faces[sample.sample_id]={valid=sample.quality_pass,sensor_id=sample.sensor_id,
            second_of_day=sample.timestamp_s%86400,observed_ids=observed}
    end
    local scope=GSA.bus_inventory.scope(selected,faces)
    scope.source='protected_reference_records'
    return scope
end
-- Detached reference review only. Deliberately never call the protected
-- Office resolver or synthesize a manifest/receipt. Use the original
-- selection and intermediate fraction over the decoded packet records.
function M.from_detached(prepared)
    if type(prepared)~='table' then return nil,'invalid_detached_preview' end
    local payload,why=GSA.bus_photo_batch.decode_payload(prepared.bytes,prepared.id,prepared.contract,prepared.calendar_time_s)
    if not payload then return nil,why end
    local faces={}
    for _,sample in ipairs(payload.photos) do
        local features=sample.observed_features
        if type(features)~='table' or features==GSA.codec.null or features==GSA.codec.empty_object then
            return nil,'invalid_detached_features'
        end
        local observed={}
        for key,feature in pairs(features) do
            if type(key)~='number' or key%1~=0 or key<1 or key>#features
                or type(feature)~='table' or type(feature.target_id)~='string' or feature.target_id=='' then
                return nil,'invalid_detached_features'
            end
        end
        for i=1,#features do
            if not features[i] then return nil,'invalid_detached_features' end
            observed[#observed+1]=features[i].target_id
        end
        faces[sample.sample_id]={valid=sample.quality_pass,sensor_id=sample.sensor_id,
            second_of_day=sample.timestamp_s%86400,observed_ids=observed}
    end
    local function review(prune)
        local selected,reason,applied=GSA.bus_photo_office_selection.select_sample_ids(payload.photos,prune)
        if not selected then return nil,reason end
        local scope=GSA.bus_inventory.scope(selected,faces)
        scope.source='detached_reference_records'
        scope.prune_applied=applied
        return scope
    end
    local kept,reason=review(false)
    if not kept then return nil,reason end
    local pruned,err=review(true)
    if not pruned then return nil,err end
    return {keep_all=kept,pruned=pruned}
end
return M
