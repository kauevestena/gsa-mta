local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_dgnss_reference.lua')
local D,J=GSA.originalDgnssReference,GSA.codec
local f=assert(io.open(filename,'rb'));local d=J.decode(f:read('*a'));f:close()
assert(d.scope=='original_core_dgnss_rental_and_base_log_reference')
assert(d.source.revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.base_price_coords==20 and d.constants.calm_subsidy_balance_strictly_below_coords==50)
assert(d.constants.required_base_minimum_openness==0.8)
assert(#d.rental_cases==11 and #d.sample_cases==11)
for _,case in ipairs(d.rental_cases) do
    local before=J.encode(case)
    local q=assert(D.freshRental(case),case.id)
    for k,v in pairs(case.expected) do assert(q[k]==v,case.id..':'..k) end
    for k in pairs(q) do assert(case.expected[k]~=nil) end
    q.balance_after_reference=-999
    assert(D.freshRental(case).balance_after_reference==case.expected.balance_after_reference)
    assert(J.encode(case)==before)
end
local markBefore=J.encode(d.prepared_mark)
for _,case in ipairs(d.sample_cases) do
    local before=J.encode(case)
    assert(D.recordingEligible(d.prepared_mark,case)==case.expected_recorded,case.id)
    assert(J.encode(case)==before and J.encode(d.prepared_mark)==markBefore)
end
local a=d.correction_example
local before=J.encode(a)
local c=assert(D.correction(a.known_position_enu,a.measured_position_enu))
for i=1,3 do assert(math.abs(c[i]-a.expected_correction_enu[i])<1e-8) end
c[1]=0
assert(math.abs(D.correction(a.known_position_enu,a.measured_position_enu)[1]+0.6)<1e-8)
assert(J.encode(a)==before)
local function changed(case,k,v)
    local copy={};for key,value in pairs(case) do copy[key]=value end;copy[k]=v;return copy
end
for _,pair in ipairs({{'calm',0},{'balance_coords',-1},{'balance_coords',math.huge},
    {'balance_coords',0.5},{'minimum_openness',0/0},{'minimum_openness',1.001},
    {'apply_calm_subsidy',1}}) do assert(D.freshRental(changed(d.rental_cases[1],pair[1],pair[2]))==nil,pair[1]) end
for _,pair in ipairs({{'timestamp_s',math.huge},{'base_openness',-1},{'mark_minimum_openness',0/0},
    {'observation_available',1},{'measured_position_present','true'}}) do
    assert(D.recordingEligible(d.prepared_mark,changed(d.sample_cases[1],pair[1],pair[2]))==nil,pair[1])
end
assert(D.recordingEligible(changed(d.prepared_mark,'window_end_s',-1),d.sample_cases[1])==nil)
assert(D.correction({1,2},{1,2,3})==nil)
assert(D.correction({math.huge,2,3},{1,2,3})==nil)
assert(D.correction({1e308,2,3},{-1e308,2,3})==nil)
assert(GSA.ledger==nil and GSA.progression==nil and GSA.gnss==nil)
for k in pairs(D) do assert(k=='freshRental' or k=='recordingEligible' or k=='correction') end
print('GSA_MTA_ORIGINAL_DGNSS_REFERENCE_PASS 11 11 1')
