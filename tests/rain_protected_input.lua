local source,fixtures=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','rain_reference_layout',
        'rain_range_replay','rain_recipe','rain_polar_replay','rain_office_density',
        'rain_office_panels','rain_office_closeout','rain_protected_input'}) do
    dofile(source..'/core/'..name..'.lua')
end
local O,J=GSA.rain_protected_input,GSA.codec
local function read(name)
    local f=assert(io.open(fixtures..'/'..name..'.json','rb'))
    local s=f:read('*a'); f:close();return J.decode(s)
end
local d,w=read('inputs'),read('expected')
assert(d.suite=='hist-08-original-protected-input/0.1.0' and d.suite==w.suite and #d.cases==6)
assert(d.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local unchanged=J.encode(d)
local reversed={}
for i=#d.artifacts,1,-1 do reversed[#reversed+1]=d.artifacts[i] end
for _,a in ipairs(d.cases) do
    local contract=a.contract
    if contract==J.null then contract=nil end
    for _,catalog in ipairs({d.artifacts,reversed}) do
        local result=assert(O.select({contract=contract,artifacts=catalog,machine_protected_batch_ids=a.receipt_ids}))
        local returns={}
        for _,item in ipairs(result.slices) do
            for _,sample in ipairs(item.slice.sample_ids) do returns[#returns+1]={sample,item.pass} end
        end
        assert(J.encode(result.batch_ids)==J.encode(w.results[a.id].batch_ids),a.id)
        assert(J.encode(returns)==J.encode(w.results[a.id].returns),a.id)
    end
end
assert(J.encode(d)==unchanged)
print('GSA_MTA_RAIN_ORIGINAL_PROTECTED_INPUT_PASS 6')

local function captured(tick,lo,hi)
    local slice=GSA.rain_polar_replay.reference_slice()
    local returns={}
    for i=lo,hi do returns[#returns+1]=slice.returns[i] end
    slice.tick=tick
    slice.time_s=tick/60
    slice.returns=returns
    return {corridor='waterfront_rain_avenue',rack_needs_calibration=false,recorded=slice}
end
local function entry(name,reg,parts)
    return {id=name,registered_at_s=reg,stage='protected',committed=true,contract='HIST-08',slices=parts}
end
local a=entry('west',1,{captured(17,1,1)})
local skip=entry('calibrate',2,{{corridor='waterfront_rain_avenue',rack_needs_calibration=true}})
local b=entry('second',3,{captured(18,2,3),captured(19,4,7)})
local view={contract='HIST-08',machine_protected_batch_ids={'second','calibrate','west'},artifacts={b,skip,a}}
local before=J.encode(view)
local off=assert(O.replay(view,'unfiltered'))
local on=assert(O.replay(view,'filtered'))
assert(off.available and on.available and off.format_valid and on.format_valid)
assert(J.encode(on.batch_ids)==J.encode({'west','calibrate','second'}))
assert(J.encode(on.source_passes)==J.encode({0,2,2,2,2,2,2}))
assert(off.report.removed_by_recipe==0 and on.report.removed_by_recipe==3)
assert(J.encode(off.report.derived_ids)==J.encode({17408,19456,19457,19458,19459}))
assert(J.encode(on.report.derived_ids)==J.encode({17408,19456,19457,19458}))
assert(J.encode(view)==before)
local excluded=assert(O.replay({contract='HIST-08',machine_protected_batch_ids={'calibrate'},artifacts={skip}},'filtered'))
assert(excluded.available and not excluded.format_valid and excluded.report.input_count==0)
local missing=assert(O.replay({contract='HIST-08',machine_protected_batch_ids={'pending'},artifacts={a}},'filtered'))
assert(not missing.available)
local broken=entry('west',1,{captured(17,1,1)})
broken.slices[1].recorded.mount.time_offset_s=1
assert(not O.replay({contract='HIST-08',machine_protected_batch_ids={'west'},artifacts={broken}},'filtered'))
print('GSA_MTA_RAIN_ORIGINAL_PROTECTED_REPLAY_PASS 7')

local review=assert(O.review_office(view,'filtered'))
local unfiltered=assert(O.review_office(view,'unfiltered'))
assert(J.encode(review.input)==J.encode(on) and J.encode(unfiltered.input)==J.encode(off))
assert(review.density.in_support==4 and unfiltered.density.in_support==5)
assert(review.density.useful_cells==300 and review.density.covered==0)
assert(not review.density.coverage_pass and not review.density.mean_density_pass)
assert(review.panels.absolute_status=='failed' and review.panels.relative_status=='insufficient_data')
assert(review.closeout.format_valid and not review.closeout.passed and review.closeout.removed_by_recipe==3)
assert(review.closeout.next=='city.rain_survey.cloud_rework')
assert(unfiltered.closeout.next=='city.rain_survey.apply_filter')
assert(J.encode(view)==before)

local none=assert(O.review_office({contract='HIST-08',machine_protected_batch_ids={'pending'},artifacts={a}},'filtered'))
assert(not none.closeout.report_available and not none.density and not none.panels)
assert(none.closeout.next=='city.office.requires_lidar')

local only_calibration=assert(O.review_office({contract='HIST-08',machine_protected_batch_ids={'calibrate'},artifacts={skip}},'filtered'))
assert(only_calibration.closeout.report_available and not only_calibration.closeout.format_valid)
assert(only_calibration.density.unique==0 and only_calibration.panels.relative_status=='insufficient_data')
assert(only_calibration.closeout.next=='city.rain_survey.cloud_rework')

local isolated=entry('isolated',1,{captured(17,1,1)})
local sparse=assert(O.review_office({contract='HIST-08',machine_protected_batch_ids={'isolated'},artifacts={isolated}},'filtered'))
assert(sparse.closeout.format_valid and sparse.closeout.removed_by_recipe==1)
assert(sparse.density.in_support==0 and sparse.closeout.next=='city.rain_survey.cloud_rework')
assert(not O.review_office({contract='HIST-08',machine_protected_batch_ids={'west'},artifacts={broken}},'filtered'))
local slices={}
for i=1,37 do slices[i]=captured(20+i,1,7) end
local packed=entry('packed',1,slices)
local function packed_view()
    return {contract='HIST-08',machine_protected_batch_ids={'packed'},artifacts={packed}}
end
-- Protect the cumulative witness from accidentally reintroducing the old
-- 64-point panel-only cap. Reject overflow before projecting the next slice.
slices[37]=nil
local multi=assert(O.review_office(packed_view(),'unfiltered'))
assert(multi.input.report.input_count==252 and multi.panels.in_office==180)
assert(not multi.closeout.passed)
slices[37]=captured(57,1,7)
assert(not O.review_office(packed_view(),'unfiltered'))
print('GSA_MTA_RAIN_ORIGINAL_PROTECTED_OFFICE_PASS 8')
