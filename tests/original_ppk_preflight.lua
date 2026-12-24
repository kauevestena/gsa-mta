local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_ppk_preflight.lua')
local P,J=GSA.originalPpkPreflight,GSA.codec
local f=assert(io.open(filename,'rb'));local d=J.decode(f:read('*a'));f:close()
assert(d.scope=='original_core_ppk_preflight_and_prepared_sigma_reference')
assert(d.source.revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.max_staleness_s==2 and d.constants.max_baseline_m==10000 and d.constants.minimum_available_openness==.1)
assert(d.constants.phase_base_sigma_m==.03 and d.constants.code_base_sigma_m==.35)
assert(d.constants.decorrelation_m_per_km==.005 and d.constants.sigma_openness_floor==.5)
assert(d.interpolation_scope=='explicit_per_epoch_availability_not_an_interpolator')
assert(#d.cases==14 and #d.sigma_cases==6)
for _,c in ipairs(d.cases) do
    local before=J.encode(c)
    local q=assert(P.reference(c),c.id)
    for k,v in pairs(c.expected) do assert(q[k]==v,c.id..':'..k) end
    for k in pairs(q) do assert(c.expected[k]~=nil) end
    q.succeeded=not q.succeeded
    assert(P.reference(c).succeeded==c.expected.succeeded)
    assert(J.encode(c)==before)
end
for _,c in ipairs(d.sigma_cases) do
    local before=J.encode(c)
    local q=assert(P.preparedSigma(c),c.id)
    assert(math.abs(q-c.expected_sigma_m)<1e-12,c.id)
    assert(J.encode(c)==before)
end
local function changed(c,k,v)
    local copy={};for key,value in pairs(c) do copy[key]=value end;copy[k]=v;return copy
end
local good=d.cases[6]
assert(P.reference(changed(good,'base_samples_s',{20,0}))==nil)
assert(P.reference(changed(good,'base_samples_s',{0,math.huge}))==nil)
assert(P.reference(changed(good,'base_samples_s',1))==nil)
assert(P.reference(changed(good,'rover_epochs',1))==nil)
for _,pair in ipairs({{'live_solution_kind','PPK'},{'timestamp_s',0/0},{'openness',1.1},
    {'baseline_m',math.huge},{'interpolation_available',1}}) do
    assert(P.reference(changed(good,'rover_epochs',{changed(good.rover_epochs[1],pair[1],pair[2])}))==nil,pair[1])
end
for _,pair in ipairs({{'profile_id',' '},{'baseline_m',10000.001},{'baseline_m',0/0},{'openness',.099},
    {'openness',1.001}}) do assert(P.preparedSigma(changed(d.sigma_cases[1],pair[1],pair[2]))==nil,pair[1]) end
assert(GSA.ledger==nil and GSA.progression==nil and GSA.gnss==nil)
for k in pairs(P) do assert(k=='reference' or k=='preparedSigma') end
print('GSA_MTA_ORIGINAL_PPK_PREFLIGHT_PASS 14 6')
