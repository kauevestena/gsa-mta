local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_ppk_control_gate.lua')
local C,J=GSA.originalPpkControlGate,GSA.codec
local f=assert(io.open(filename,'rb'));local d=J.decode(f:read('*a'));f:close()
assert(d.scope=='original_core_ppk_control_gate_reference_before_filter_update')
assert(d.source.revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.constants.axis_standardized_residual_limit==3 and d.constants.mahalanobis_distance_limit==3.76)
assert(#d.cases==13)
for _,c in ipairs(d.cases) do
    local before=J.encode(c)
    local q=assert(C.reference(c),c.id)
    for k,v in pairs(c.expected) do
        if k=='mahalanobis_distance' then assert(math.abs(q[k]-v)<1e-10,c.id)
        else assert(q[k]==v,c.id..':'..k) end
    end
    for k in pairs(q) do assert(c.expected[k]~=nil) end
    q.applied=not q.applied
    assert(C.reference(c).applied==c.expected.applied)
    assert(J.encode(c)==before)
end
local bad=d.invalid_non_reserved_sigma
assert(bad.expected=='ArgumentOutOfRangeException_before_filter_update')
local q,reason=C.reference(bad)
assert(q==nil and reason=='invalid_declared_sigma')
local function changed(c,k,v)
    local copy={};for key,value in pairs(c) do copy[key]=value end;copy[k]=v;return copy
end
local good=d.cases[1]
for _,pair in ipairs({{'point_id',''},{'is_checkpoint',1},{'reserved_ids',1},{'declared_sigma_m',math.huge},
    {'residual_enu_m',{0,0,0/0}},{'prior_position_covariance_m2',{{.75,1,0},{0,.75,0},{0,0,.75}}},
    {'prior_position_covariance_m2',{{-1,0,0},{0,.75,0},{0,0,.75}}}}) do
    assert(C.reference(changed(good,pair[1],pair[2]))==nil,pair[1])
end
assert(GSA.ledger==nil and GSA.progression==nil and GSA.gnss==nil)
for k in pairs(C) do assert(k=='reference') end
print('GSA_MTA_ORIGINAL_PPK_CONTROL_GATE_PASS 13 1')
