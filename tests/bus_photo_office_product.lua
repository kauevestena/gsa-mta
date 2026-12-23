GSA={}
for _,m in ipairs({'codec','bus_photo_office_selection','bus_photo_office_product'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local J,M=GSA.codec,GSA.bus_photo_office_product
local f=assert(io.open('tests/fixtures/hist-05-original-office-product.json','rb'))
local casefile=J.decode(f:read('*a'),true);f:close()
assert(#casefile.cases==5)
for _,case in ipairs(casefile.cases) do
    local before=J.encode(case.input)
    assert(J.encode(assert(M.reference(case.input)))==J.encode(case.expected),case.case)
    assert(J.encode(case.input)==before)
end
local function copy() return J.decode(J.encode(casefile.cases[1].input),true) end
local bad=copy();bad.mode='unknown'
assert(select(2,M.reference(bad))=='invalid_office_mode')
bad=copy();bad.artifacts[1].start_time_s=J.null
assert(select(2,M.reference(bad))=='invalid_acquisition_start')
bad=copy();bad.artifacts[1].samples[1].observed_features=nil
assert(select(2,M.reference(bad))=='missing_privacy_evidence')
bad=copy();bad.artifacts[1].samples[1].privacy_masks=J.empty_object
assert(select(2,M.reference(bad))=='missing_privacy_evidence')
bad=copy();bad.artifacts[1].samples[1].observed_features[1].requires_privacy_review='yes'
assert(select(2,M.reference(bad))=='invalid_privacy_feature')
bad=copy();bad.artifacts[1].samples[1].privacy_masks[1].target_id=''
assert(select(2,M.reference(bad))=='invalid_privacy_mask')
print('GSA_MTA_ORIGINAL_BUS_OFFICE_PRODUCT_PASS 5 6')
