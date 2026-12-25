-- Prepared selected-record review only. Not loaded by the MTA resource.
-- No pixels, mask authorization, custody, native proof or delivery.
local R={}

local function list(value)
    assert(type(value)=='table','missing prepared array')
    local count=0
    for key in pairs(value) do
        assert(type(key)=='number' and key%1==0 and key>=1 and key<=#value,'invalid sparse array')
        count=count+1
    end
    assert(count==#value,'invalid prepared array')
    return value
end

function R.evaluate(source,recipe,submission,Fraction,Coverage,Codec)
    assert(type(submission)=='table','missing submission')
    local ids,validity,by_id={},{},{}
    for _,record in ipairs(list(source)) do
        assert(type(record.id)=='string' and #record.id>0 and type(record.valid)=='boolean','invalid prepared photo')
        if by_id[record.id] then
            assert(Codec.encode(by_id[record.id])==Codec.encode(record),'conflicting prepared photo ID')
        else
            ids[#ids+1]=record.id
            validity[record.id]=record.valid
            by_id[record.id]=record
        end
    end
    local selected=Fraction.evaluate({photo_ids=ids,validity_by_photo_id=validity},recipe)
    assert(#selected.selected_photo_ids>0,'no selected photos to review')
    local photos={}
    local privacy=true
    local fmt=submission.schema_version==1 and submission.delivery_format=='gsa_bundle_v1'
        and submission.full_texture_persisted==false and #list(submission.corrupt_sample_errors)==0
    for _,id in ipairs(selected.selected_photo_ids) do
        local record=by_id[id]
        local applied={}
        for _,mask in ipairs(list(record.masks)) do
            assert(type(mask.target)=='string' and #mask.target>0 and type(mask.applied)=='boolean','invalid prepared mask')
            if mask.applied then applied[mask.target]=true else privacy=false end
        end
        for _,target in ipairs(list(record.privacy_required_targets)) do
            assert(type(target)=='string' and #target>0,'invalid prepared privacy target')
            if not applied[target] then privacy=false end
        end
        -- Quality rejection does not remove privacy or format requirements
        -- for a record which remains in the selected product.
        fmt=fmt and record.full_texture_persisted==false and record.thumbnail_full_texture_persisted==false
        photos[#photos+1]={photo_id=id,photo_valid=record.valid,
            observed_facade_ids=list(record.facades),projected_cell_ids=list(record.cells)}
    end
    local support=Coverage.evaluate(photos)
    return {selected_photo_ids=selected.selected_photo_ids,valid_photo_count=selected.valid_photo_count,
        reviewed_photo_count=#selected.selected_photo_ids,coverage_cells=support.covered_cell_count,
        required_facade_count=support.observed_facade_count,area_passed=support.coverage_passed,
        all_facades_passed=support.all_facades_passed,valid_fraction_passed=selected.fraction_passed,
        privacy_redacted=privacy,format_valid=fmt}
end

return R
