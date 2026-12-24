local root, filename = assert(arg[1]), assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_fleet_service_quotes.lua')
local Q,J=GSA.originalFleetServiceQuote,GSA.codec
local f=assert(io.open(filename,'rb'));local data=J.decode(f:read('*a'));f:close()
assert(data.scope=='original_core_fleet_service_quote_reference_only')
assert(data.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#data.cases==29)
local kinds={}
for _,case in ipairs(data.cases) do
    local before=J.encode(case)
    local actual=assert(Q.reference(case),case.id)
    assert(actual.eligible==case.expected.eligible,case.id)
    assert(actual.base_fee_coords==case.expected.base_fee_coords,case.id)
    assert(actual.final_fee_coords==case.expected.final_fee_coords,case.id)
    assert(math.abs(actual.discount_fraction-case.expected.discount_fraction)<1e-15,case.id)
    assert(J.encode(case)==before,case.id)
    actual.final_fee_coords=-999
    assert(Q.reference(case).final_fee_coords==case.expected.final_fee_coords,case.id)
    kinds[case.kind]=true
end
local count=0;for _ in pairs(kinds) do count=count+1 end;assert(count==10)
-- Additional explicit-domain and non-mutation checks, independent of the fixture.
local case=data.cases[1]
local function with(key,value)
    local copy={};for k,v in pairs(case) do copy[k]=v end;copy[key]=value;return copy
end
for _,pair in ipairs({{'platform_level',-1},{'platform_level',7},{'damage_points',-1},
    {'damage_points',0/0},{'negotiation_rank',4},{'negotiation_rank',1.5},{'platform_price_coords',math.huge},
    {'sensors_value_coords',2147483647},{'contract_value_coords',-1},{'insured_value_coords','1'},
    {'insured_policy_active',1},{'insured_platform_matches','false'},{'apply_negotiation_discount',0},{'kind','unknown'}}) do
    assert(Q.reference(with(pair[1],pair[2]))==nil,pair[1])
end
assert(Q.reference(nil)==nil)
local claim
for _,c in ipairs(data.cases) do if c.id=='claim_discount_disallowed' then claim=c end end
assert(claim)
local noAsset={};for k,v in pairs(claim) do noAsset[k]=v end;noAsset.insured_value_coords=0
local q=assert(Q.reference(noAsset));assert(not q.eligible and q.base_fee_coords==0 and q.discount_fraction==0)
local custody=data.insurance_custody_reference
assert(custody.vehicle_restored and custody.insured_sensors_restored and not custody.lost_pending_batches_restored and custody.already_protected_batch_preserved)
-- No execution or payout API is introduced by this reference.
for k in pairs(Q) do assert(k=='reference') end
assert(GSA.ledger==nil and GSA.progression==nil)
print('GSA_MTA_ORIGINAL_FLEET_SERVICE_QUOTES_PASS 10 29')
