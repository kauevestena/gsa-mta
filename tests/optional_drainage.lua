local root = assert(arg[1])
for _, name in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','drainage'}) do
    dofile(root..'/core/'..name..'.lua')
end
local D,J=GSA.drainage,GSA.codec
local tests={
    {'proc_drenagem_drainage_east_7','drainage_east',16,{7,9,11,12},10},
    {'proc_drenagem_drainage_west_8','drainage_west',14,{1,3,4,5},2},
    {'proc_drenagem_drainage_east_21','drainage_east',16,{7,8,9,10,11,12},1},
    {'proc_drenagem_drainage_west_22','drainage_west',14,{1,2,3,4,5,6},7},
}
local function capture(survey,i,dx)
    return D.capture(survey,{100+(i-1)*15+dx,200,10},{0,0,0})
end
local function report(survey)
    return D.report(survey,D.build(survey))
end
for _,case in ipairs(tests) do
    local id,variant,storage,selection,wrong=case[1],case[2],case[3],case[4],case[5]
    local info=assert(D.optional_offer(id))
    assert(info.variant==variant and info.minimum_platform_level==0 and info.storage_units==storage)
    assert(info.base_coords==220+25*#selection and info.base_xp==75+5*#selection and info.city_hall_reputation==1)
    local survey=D.new({100,200,10},3,0,variant,id)
    assert(not pcall(D.restore,survey,variant) and not pcall(D.restore,survey,'ordinary',id))
    local wrong_capture,reason=capture(survey,wrong,-2)
    assert(not wrong_capture and reason=='unassigned_target' and #survey.exposures==0)
    for i, index in ipairs(selection) do
        assert(info.target_ids[i]==string.format('manhole_%02d',index))
        assert(capture(survey,index,-2).ray)
        if i<#selection then assert(capture(survey,index,2).ray) end
    end
    assert(D.inspect(survey).next_side=='east' and not D.inspect(survey).raining)
    survey.redacted_through=#survey.exposures
    assert(D.evaluate_optional(report(survey),id).reason=='missing_features')
    assert(capture(survey,selection[#selection],2).ray)
    assert(D.evaluate_optional(report(survey),id).reason=='privacy_not_redacted')
    survey.redacted_through=#survey.exposures
    local persisted = D.restore(J.decode(J.encode(survey)),variant,id)
    assert(J.encode(persisted)==J.encode(survey))
    local result=report(survey)
    assert(result.checkpoint_count==#selection and result.absolute_rmse_m>0 and result.absolute_rmse_m<2)
    assert(result.feature_count==#selection and D.evaluate_optional(result,id).status=='approved')
    local other_bundle=D.build(survey)
    other_bundle.contract_id=D.contract_id
    assert(D.evaluate_optional(D.report(survey,other_bundle),id).reason=='format_invalid')
    assert(D.evaluate(result).reason=='missing_features')
    local tampered=J.decode(J.encode(survey))
    tampered.exposures[1].position[1]=(wrong-1)*15-2
    assert(not pcall(D.restore,tampered,variant,id))
    result.absolute_rmse_m=2; result.valid_image_fraction=0.8
    assert(D.evaluate_optional(result,id).status=='approved')
    result.absolute_rmse_m=2.001
    assert(D.evaluate_optional(result,id).reason=='absolute_rmse')
    result.absolute_rmse_m=2; result.valid_image_fraction=0.799
    assert(D.evaluate_optional(result,id).reason=='image_quality')
    result.valid_image_fraction=1; result.feature_ids[1]=string.format('manhole_%02d',wrong)
    assert(D.evaluate_optional(result,id).reason=='missing_features')
    result.feature_ids[1]=info.target_ids[1]
    result.absolute_rmse_m=2; result.valid_image_fraction=0.8
    local minimum=assert(D.optional_quote(result,id,28800))
    assert(minimum.coords==math.floor(0.8*info.base_coords) and minimum.xp==math.floor(0.8*info.base_xp) and minimum.stars==1 and minimum.city_hall_reputation==1)
    result.absolute_rmse_m=0.5; result.valid_image_fraction=0.98
    local excellent=assert(D.optional_quote(result,id,28800))
    assert(excellent.coords==info.base_coords and excellent.xp==info.base_xp and excellent.stars==5 and excellent.city_hall_reputation==3)
    local on_expiry=assert(D.optional_quote(result,id,43200))
    assert(on_expiry.coords==math.floor(0.8*info.base_coords) and on_expiry.xp==info.base_xp)
    local after, why=D.optional_quote(result,id,43200.01)
    assert(after==nil and why=='expired')
    assert(not D.optional_quote(result,id,-1) and not D.optional_quote(result,id))
    result.format_valid=false
    assert(not D.optional_quote(result,id,0))
end
print('GSA_MTA_OPTIONAL_DRAINAGE_SCOPE_PASS')
print('GSA_MTA_OPTIONAL_DRAINAGE_QUOTE_PASS')
print('GSA_MTA_OPTIONAL_DRAINAGE_FULL_ROUTES_PASS')
