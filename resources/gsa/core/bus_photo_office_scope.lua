-- The original city Bus Corridor fraction on verified protected reference
-- records, after recipe selection and product-source ordering. No real
-- camera, redaction, format/triangulation verdict or settlement.
local M={}
GSA.bus_photo_office_scope=M
local function selected_scope(artifacts,product)
    if product.status~='ready_for_recipe' then return nil,'upload_first' end
    local batches={}
    for _,batch in ipairs(artifacts) do
        local photos={}
        for _,sample in ipairs(batch.samples) do photos[sample.sample_id]=sample end
        batches[batch.batch_id]=photos
    end
    local selected,faces,samples={},{},{}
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
        samples[#samples+1]=sample
        faces[sample.sample_id]={valid=sample.quality_pass,sensor_id=sample.sensor_id,
            second_of_day=sample.timestamp_s%86400,observed_ids=observed}
    end
    local scope=GSA.bus_inventory.scope(selected,faces)
    scope.source='protected_reference_records'
    return scope,nil,samples
end
function M.from_prepared(rows,machine_ids,prune,mode,privacy_masks_applied,hash)
    local artifacts,why=GSA.bus_photo_office_selection.inspect_prepared(rows,machine_ids,hash)
    if not artifacts then return nil,why end
    local product,err=GSA.bus_photo_office_product.reference({contract_id='HIST-05',
        prune_rejected=prune,mode=mode,privacy_masks_applied=privacy_masks_applied,artifacts=artifacts})
    if not product then return nil,err end
    local scope,reason=selected_scope(artifacts,product)
    return scope,reason
end
-- Construct estimated rays exclusively from the decoded 2D observations,
-- declared calibration and estimated pose/mount. Never use stop truth.
local function detached_ray(sample,target)
    local packet=sample.camera_packet
    if sample.source~='original_reference_simulation' or type(packet)~='table'
        or type(packet.estimated_pose)~='table' or type(packet.mount_estimate)~='table'
        or type(packet.quality)~='table' or packet.quality.passed~=sample.quality_pass
        or packet.estimated_pose.time_s~=sample.timestamp_s or sample.estimated_pose_calendar_s~=sample.timestamp_s
        or packet.mount_estimate.estimated_time_offset_s~=0 then return nil,'invalid_detached_camera_packet' end
    local matched={}
    for _,f in ipairs(sample.observed_features) do if f.target_id==target then matched[#matched+1]=f end end
    if #matched~=1 then return nil,'missing_or_ambiguous_detached_pixel' end
    return GSA.bus_reference_sweep.estimated_ray({
        source=sample.source,estimated_body_pose=packet.estimated_pose,
        faces={{sensor_id=sample.sensor_id,technical_quality=packet.quality,
            lever_arm_body_m=packet.mount_estimate.lever_arm_body_m,
            sensor_to_body_xyzw=packet.mount_estimate.sensor_to_body_xyzw,
            intrinsics=packet.intrinsics,features=matched}},
    },sample.sensor_id,target)
end
local function geometry(samples,scope,source)
    local selected={}
    for _,id in ipairs(scope.fraction_face_ids) do selected[id]=true end
    local rows={}
    for _,target in ipairs(GSA.bus_lane.required_stop_ids()) do
        local rays={}
        for _,sample in ipairs(samples) do
            if selected[sample.sample_id] and sample.quality_pass then
                local seq=sample.sequence
                if type(seq)=='number' and seq>=0 and seq%1==0 and seq<=9007199254740991
                    and sample.sample_id==sample.sensor_id..'_'..string.format('%06.0f',seq) then
                    local ray=detached_ray(sample,target)
                    if ray then rays[#rays+1]={id=sample.sample_id,sequence=seq,ray=ray} end
                end
            end
        end
        local row={target_id=target,source=source or 'detached_reference_records'}
        for i=1,#rays do
            for j=i+1,#rays do
                if rays[i].sequence~=rays[j].sequence then
                    local result=GSA.camera.triangulate(rays[i].ray,rays[j].ray,250)
                    if result then
                        row.estimate_enu_m=result.enu_m
                        row.convergence_rad=result.convergence_rad
                        row.ray_separation_m=result.ray_separation_m
                        row.sample_ids={rays[i].id,rays[j].id}
                        break
                    end
                end
            end
            if row.sample_ids then break end
        end
        rows[#rows+1]=row
    end
    return rows
end

-- Read-only protected intermediate review. The caller independently verifies
-- account ownership and registration; no privacy confirmation is requested
-- or manufactured. The result remains a reference record, not delivery QC.
function M.review_prepared(rows,machine_ids,prune,hash)
    local artifacts,why=GSA.bus_photo_office_selection.inspect_prepared(rows,machine_ids,hash)
    if not artifacts then return nil,why end
    local product,err=GSA.bus_photo_office_product.reference({contract_id='HIST-05',
        prune_rejected=prune,mode='Technical',privacy_masks_applied=false,artifacts=artifacts})
    if not product then return nil,err end
    local scope,reason,samples=selected_scope(artifacts,product)
    if not scope then return nil,reason end
    return {product=product,scope=scope,
        geometry=geometry(samples,scope,'protected_reference_records')}
end

-- Detached reference review only. Deliberately never call the protected
-- Office resolver or synthesize a manifest/receipt. Use the original
-- selection and intermediate fraction over the decoded packet records.
function M.from_detached(prepared)
    if type(prepared)~='table' then return nil,'invalid_detached_preview' end
    local payload,why=GSA.bus_photo_batch.decode_payload(prepared.bytes,prepared.id,prepared.contract,prepared.calendar_time_s)
    if not payload then return nil,why end
    -- The temporary review accepts at most two six-face sweeps.
    if #payload.photos>12 then return nil,'detached_preview_limit' end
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
    return {keep_all=kept,pruned=pruned,geometry=geometry(payload.photos,pruned)}
end
return M
