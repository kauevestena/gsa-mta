-- HIST-05's original intermediate stop inventory only.
-- No authority to award, buy a Kombi, settle HIST-05 or unlock HIST-06.
GSA = GSA or {}
local I={}
GSA.bus_inventory=I
local required={
    'bus_stop_port_01','bus_stop_port_02','bus_stop_port_03',
    'bus_stop_waterfront_01','bus_stop_waterfront_02','bus_stop_waterfront_03'
}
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
            if f.sensor_id:sub(1,11)=='camera-360-' and f.second_of_day>=36000 and f.second_of_day<57600 then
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

    local ids={}
    for id in pairs(inputs.check_truth) do ids[#ids+1]=id end
    table.sort(ids)
    local sum,n=0,0
    for _,id in ipairs(ids) do
        local truth,estimate=inputs.check_truth[id],inputs.estimated_checks[id]
        if point(truth) and point(estimate) then
            local e,no,u=estimate[1]-truth[1],estimate[2]-truth[2],estimate[3]-truth[3]
            sum=sum+e*e+no*no+u*u
            n=n+1
        end
    end
    r.independent_check_count=n
    if n>=3 then r.absolute_rmse_m=math.sqrt(sum/n) end
    r.absolute_rmse_passed=r.absolute_rmse_m~=nil and r.absolute_rmse_m<=6+1e-12
    r.intermediate_inventory_passed=r.all_required_features and r.valid_image_fraction_passed
        and r.privacy_redacted and r.format_valid and r.absolute_rmse_passed
    return r
end
