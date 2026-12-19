-- This consumes the exact shared report-level witnesses. Acquisition,
-- protected offload, and geometry reconstruction use separate tests.
local resource, fixture_path = assert(arg[1]), assert(arg[2])
for _, module in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle','drainage'}) do
  dofile(resource..'/core/'..module..'.lua')
end
local f=assert(io.open(fixture_path,'rb'))
local q=GSA.codec.decode(f:read('*a')); f:close()
assert(q.contract=='hist-02-delivery-qc' and #q.cases==10)
local reasons={feature_completeness='missing_features',valid_image_fraction='image_quality',absolute_rmse='absolute_rmse',
  insufficient_checkpoints='absolute_rmse',privacy_redacted='privacy_not_redacted',format_valid='format_invalid'}
for _,case in ipairs(q.cases) do
  local x={}
  for k,v in pairs(q.base_input) do x[k]=v end
  for k,v in pairs(case.input) do x[k]=v end
  local resolved, count={},0
  for _,id in ipairs(x.resolved_ids) do resolved[id]=true end
  for i=1,GSA.drainage.target_count do if resolved[('manhole_%02d'):format(i)] then count=count+1 end end
  local usable,squares=0,0
  for _,ok in ipairs(x.usable_images) do if ok then usable=usable+1 end end
  for _,v in ipairs(x.check_residuals_enu_m) do
    squares=squares+v[1]^2+v[2]^2+v[3]^2
  end
  local checks=#x.check_residuals_enu_m
  local review=GSA.drainage.evaluate({
    feature_count=count, valid_image_fraction=#x.usable_images>0 and usable/#x.usable_images or 0,
    checkpoint_count=checks,absolute_rmse_m=checks>=3 and math.sqrt(squares/checks) or nil,
    privacy_redacted=x.privacy_redacted,format_valid=x.format_valid,
  })
  assert(#case.expected_failures<=1, case.id)
  local failure=case.expected_failures[1]
  assert((not failure and review.status=='approved') or (failure and review.reason==reasons[failure]),case.id)
  print(case.id,review.reason or review.status)
end
print('GSA_MTA_HIST02_SHARED_DELIVERY_CASES_PASS 10')
