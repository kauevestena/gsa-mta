-- HIST-05's original intermediate stop inventory only.
-- No authority to award, buy a Kombi, settle HIST-05 or unlock HIST-06.
GSA = GSA or {}
local I={}
GSA.bus_inventory=I
local reference_range_m=250 -- original FeatureInventoryTriangulator bound
local required=GSA.bus_lane.required_stop_ids()
local required_set={}
for _,id in ipairs(required) do required_set[id]=true end

local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end
local function point(p)
    return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3])
end

function I.scope(selected,faces)
    local seen,full,scoped={}, {}, {}
    local valid=0
    for _,id in ipairs(selected) do
        if not seen[id] then
            local f=faces[id]
            assert(type(id)=='string' and id~='' and type(f)=='table' and type(f.valid)=='boolean'
                and type(f.sensor_id)=='string' and type(f.observed_ids)=='table'
                and finite(f.second_of_day) and f.second_of_day>=0 and f.second_of_day<86400,
                'invalid selected bus face')
            seen[id]=true
            full[#full+1]=id
            if f.sensor_id:sub(1,11)=='camera-360-' and GSA.bus_lane.is_open(f.second_of_day) then
                for _,feature in ipairs(f.observed_ids) do
                    if required_set[feature] then
                        scoped[#scoped+1]=id
                        if f.valid then valid=valid+1 end
                        break
                    end
                end
            end
        end
    end
    table.sort(full)
    table.sort(scoped)
    local fraction=#scoped>0 and valid/#scoped or 0
    return {full_selected_sweep_ids=full,fraction_face_ids=scoped,valid_face_count=valid,
        valid_image_fraction=fraction,valid_image_fraction_passed=#scoped>0 and fraction+1e-12>=.9}
end


-- Two exact shared fictional Office selections. No live faces, check
-- coordinates, privacy status, format verdict or delivery are created.
function I.intermediate_scope_examples()
    local faces={}
    local function face(id,sensor,second,valid,observed)
        faces[id]={sensor_id=sensor,second_of_day=second,valid=valid,observed_ids=observed}
    end
    face("p01","camera-360-front",36000,true,{"bus_stop_port_01","bus_stop_port_02"})
    face("p02","camera-360-front",36001,true,{"bus_stop_port_02"})
    face("p03","camera-360-front",36002,true,{"bus_stop_port_03"})
    face("p04","camera-360-front",36003,true,{"bus_stop_port_03"})
    face("p05","camera-360-front",40000,true,{"bus_stop_waterfront_01"})
    face("p06","camera-360-front",42000,true,{"bus_stop_waterfront_02"})
    face("p07","camera-360-front",44000,true,{"bus_stop_waterfront_03"})
    face("p08","camera-360-front",54000,true,{"bus_stop_waterfront_02"})
    face("p09","camera-360-front",57599,true,{"bus_stop_waterfront_03"})
    face("q01","camera-360-front",54001,false,{"bus_stop_waterfront_02"})
    face("q02","camera-360-back",57599,false,{"bus_stop_waterfront_03"})
    face("x-early","camera-360-front",35999,true,{"bus_stop_port_01"})
    face("x-close","camera-360-front",57600,true,{"bus_stop_waterfront_03"})
    face("x-non-panorama","camera-front",40000,true,{"bus_stop_port_02"})
    face("x-non-target","camera-360-back",40000,false,{"unrelated-street-feature"})
    local cases={}
    cases["inclusive-limit"]={"p01","p02","p03","p04","p05","p06","p07","p08","p09","p01","q01","x-early","x-close","x-non-panorama","x-non-target"}
    cases["one-more-invalid"]={"p01","p02","p03","p04","p05","p06","p07","p08","p09","p01","q01","q02","x-early","x-close","x-non-panorama","x-non-target"}
    return {suite="hist-05-intermediate-face-scope/0.1.0",required_stop_ids=GSA.bus_lane.required_stop_ids(),faces=faces,cases=cases}
end

local function reference_index(sweeps)
    if type(sweeps)~='table' then return nil,'invalid_reference_selection' end
    local references={}
    local sensors={'front','right','back','left','up','down'}
    for _,sweep in ipairs(sweeps) do
        if type(sweep)~='table' or type(sweep.id)~='string' or not sweep.id:match('^[%w_-]+$')
            or references[sweep.id] then return nil,'invalid_reference_sweep_id' end
        local observation=sweep.observation
        if type(observation)~='table' or observation.source~='original_reference_simulation'
            or type(observation.faces)~='table' or #observation.faces~=6
            or not finite(observation.second_of_day)
            or not GSA.bus_lane.is_open(observation.second_of_day) then
            return nil,'invalid_reference_observation'
        end
        local face_by_sensor={}
        for ordinal,suffix in ipairs(sensors) do
            local face=observation.faces[ordinal]
            local sensor='camera-360-'..suffix
            if type(face)~='table' or face.sensor_id~=sensor then
                return nil,'invalid_reference_face'
            end
            face_by_sensor[sensor]=face
        end
        references[sweep.id]={faces=face_by_sensor,observation=observation,second_of_day=observation.second_of_day}
    end
    return references
end

local function reference_face(references,id)
    local sweep,sensor
    if type(id)=='string' then sweep,sensor=id:match('^([%w_-]+)/([^/]+)$') end
    local ref=references[sweep]
    local face=ref and ref.faces[sensor]
    return face,ref,sensor
end

-- Replay selected reference-simulation faces through the existing Office
-- fraction only. Never return fabricated image receipts, masks or approval.
-- Caller IDs identify separate fixture shutter events; faces are addressed
-- as <sweep-id>/<sensor-id>. This is not a native or persisted adapter.
function I.scope_reference(sweeps,selected)
    if type(sweeps)~='table' or type(selected)~='table' then
        return nil,'invalid_reference_selection'
    end
    local references,err=reference_index(sweeps)
    if not references then return nil,err end
    local scoped_inputs={}
    for _,id in ipairs(selected) do
        local face,ref,sensor=reference_face(references,id)
        if not face then return nil,'unknown_reference_face' end
        if not scoped_inputs[id] then
            if type(face.technical_quality)~='table' or type(face.technical_quality.passed)~='boolean'
                or type(face.features)~='table' then
                return nil,'missing_reference_technical_quality'
            end
            local ids={}
            for _,feature in ipairs(face.features) do
                if type(feature)~='table' or type(feature.target_id)~='string' or feature.target_id=='' then
                    return nil,'invalid_reference_feature'
                end
                ids[#ids+1]=feature.target_id
            end
            scoped_inputs[id]={valid=face.technical_quality.passed,observed_ids=ids,
                second_of_day=ref.second_of_day,sensor_id=sensor}
        end
    end
    local result=I.scope(selected,scoped_inputs)
    result.source='original_reference_simulation'
    return result
end

-- Reconstruct a required stop from a user-selected pair in the labeled
-- simulator. This result is not a confirmed Office feature or a receipt.
function I.reconstruct_reference_pair(sweeps,selected,first_id,second_id,target_id)
    if type(selected)~='table' then return nil,'invalid_reference_selection' end
    if not required_set[target_id] then return nil,'unknown_required_stop' end
    if type(first_id)~='string' or type(second_id)~='string' then return nil,'unknown_reference_face' end
    if first_id==second_id then return nil,'duplicate_reference_face' end
    local references,err=reference_index(sweeps)
    if not references then return nil,err end
    local found_first,found_second=false,false
    for _,id in ipairs(selected) do
        if not reference_face(references,id) then return nil,'unknown_reference_face' end
        found_first=found_first or id==first_id
        found_second=found_second or id==second_id
    end
    if not found_first or not found_second then return nil,'reference_face_not_selected' end
    local _,a_ref,a_sensor=reference_face(references,first_id)
    local _,b_ref,b_sensor=reference_face(references,second_id)
    local a,why=GSA.bus_reference_sweep.estimated_ray(a_ref.observation,a_sensor,target_id)
    if not a then return nil,why,first_id end
    local b,another=GSA.bus_reference_sweep.estimated_ray(b_ref.observation,b_sensor,target_id)
    if not b then return nil,another,second_id end
    -- Original CitySurveyInventory's per-ray closest point bound. Do not
    -- infer range from the midpoint or use surveyed stop truth to fit.
    local result,failure=GSA.camera.triangulate(a,b,reference_range_m)
    if not result then return nil,failure end
    result.source='original_reference_simulation'
    result.target_id=target_id
    result.face_ids={first_id,second_id}
    return result
end

-- A bounded, read-only rehearsal of whether distinct recorded shutter
-- events contain any acceptable pair. It does not rank pairs, confirm a
-- feature or create an Office product; the user still makes selections.
function I.practice_geometry_summary(sweeps,selected)
    if type(sweeps)~='table' or #sweeps>24 then return nil,'invalid_practice_log' end
    local scope,err=I.scope_reference(sweeps,selected)
    if not scope then return nil,err end
    local refs=assert(reference_index(sweeps))
    local rows={}
    for _,id in ipairs(required) do
        local candidates,shutters={},{}
        for _,face_id in ipairs(scope.fraction_face_ids) do
            local face,ref,sensor=reference_face(refs,face_id)
            if face.technical_quality.passed then
                local ray=GSA.bus_reference_sweep.estimated_ray(ref.observation,sensor,id)
                if ray then
                    local shutter=face_id:match('^([^/]+)/')
                    shutters[shutter]=true
                    candidates[#candidates+1]={id=face_id,shutter=shutter,ray=ray}
                end
            end
        end
        local row={id=id,usable_shutters=0}
        for _ in pairs(shutters) do row.usable_shutters=row.usable_shutters+1 end
        for i=1,#candidates do
            local a=candidates[i]
            for j=i+1,#candidates do
                local b=candidates[j]
                if a.shutter~=b.shutter then
                    local result=GSA.camera.triangulate(a.ray,b.ray,reference_range_m)
                    if result then
                        row.example_face_ids={a.id,b.id}
                        row.convergence_deg=math.deg(result.convergence_rad)
                        break
                    end
                end
            end
            if row.example_face_ids then break end
        end
        rows[#rows+1]=row
    end
    return rows
end

local function privacy_pass(face)
    local masks,needs=face.privacy_masks,face.requires_privacy_review
    if type(masks)~='table' or type(needs)~='table' then return false end
    local applied={}
    for _,m in ipairs(masks) do
        if type(m)~='table' or m.applied~=true or type(m.target_id)~='string' then return false end
        applied[m.target_id]=true
    end
    for _,target in ipairs(needs) do if not applied[target] then return false end end
    return true
end

-- Independent surveyed coordinates are used only here, not by the estimator.
function I.independent_check_accuracy(check_truth,estimated_checks)
    local ids={}
    for id in pairs(check_truth) do ids[#ids+1]=id end
    table.sort(ids)
    local sum,n=0,0
    for _,id in ipairs(ids) do
        local truth,estimate=check_truth[id],estimated_checks[id]
        if point(truth) and point(estimate) then
            local e,no,u=estimate[1]-truth[1],estimate[2]-truth[2],estimate[3]-truth[3]
            sum=sum+e*e+no*no+u*u
            n=n+1
        end
    end
    local rmse
    if n>=3 then rmse=math.sqrt(sum/n) end
    return n,rmse,rmse~=nil and rmse<=6+1e-12
end

-- Reconstructed positions and independent check truth enter only QC. The
-- transport/capture adapter must supply the actual selected derived sweep.
function I.review(inputs)
    local r=I.scope(inputs.selection,inputs.faces)
    local missing={}
    for _,id in ipairs(required) do
        local estimate=inputs.reconstructed[id]
        if type(estimate)~='table' or estimate.confirmed~=true or estimate.status~='resolved'
            or not point(estimate.enu_m) then missing[#missing+1]=id end
    end
    r.missing_stop_ids=missing
    r.all_required_features=#missing==0
    r.privacy_redacted=true
    local bundle=inputs.format
    r.format_valid=type(bundle)=='table' and bundle.schema_version==1
        and bundle.delivery_format=='gsa_bundle_v1' and bundle.full_texture_persisted==false
        and (bundle.corrupt_sample_errors==nil
            or (type(bundle.corrupt_sample_errors)=='table' and next(bundle.corrupt_sample_errors)==nil))
        and (#r.full_selected_sweep_ids>0 or next(inputs.reconstructed)~=nil or next(inputs.estimated_checks)~=nil)
    -- Never restrict privacy/format to the subset used for the 90% metric.
    for _,id in ipairs(r.full_selected_sweep_ids) do
        local f=inputs.faces[id]
        r.privacy_redacted=r.privacy_redacted and privacy_pass(f)
        r.format_valid=r.format_valid and f.full_texture_persisted==false
            and type(f.thumbnail)=='table' and f.thumbnail.full_texture_persisted==false
    end

    r.independent_check_count,r.absolute_rmse_m,r.absolute_rmse_passed=
        I.independent_check_accuracy(inputs.check_truth,inputs.estimated_checks)
    r.intermediate_inventory_passed=r.all_required_features and r.valid_image_fraction_passed
        and r.privacy_redacted and r.format_valid and r.absolute_rmse_passed
    return r
end
