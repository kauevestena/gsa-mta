local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_sensor_quotes.lua')
local Q,J=GSA.originalSensorQuotes,GSA.codec
local f=assert(io.open(filename,'rb'));local d=J.decode(f:read('*a'));f:close()
assert(d.scope=='original_core_sensor_quote_reference_before_debit')
assert(d.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(d.catalog_constants.navigation_gnss_upgrade_price_coords==180 and d.catalog_constants.lidar_basic_upgrade_price_coords==5000)
assert(d.catalog_constants.lidar_required_level==4 and d.catalog_constants.discount_cap==0.15)
assert(#d.cases==22)
for _,case in ipairs(d.cases) do
    local before=J.encode(case)
    local q=assert(Q.reference(case),case.id)
    for k,v in pairs(case.expected) do
        if k=='discount_fraction' then assert(math.abs(q[k]-v)<1e-15,case.id)
        else assert(q[k]==v,case.id..':'..k) end
    end
    for k in pairs(q) do assert(case.expected[k]~=nil) end
    q.final_price_coords=-999
    assert(Q.reference(case).final_price_coords==case.expected.final_price_coords)
    assert(J.encode(case)==before)
end
local basic=d.cases[1];local grade
for _,case in ipairs(d.cases) do if case.id=='rtk_original_test' then grade=case end end
assert(grade)
local function changed(case,k,v)
    local copy={};for key,value in pairs(case) do copy[key]=value end;copy[k]=v;return copy
end
for _,pair in ipairs({{'kind','unknown'},{'base_price_coords',-1},{'base_price_coords',math.huge},
    {'platform_level',7},{'global_reputation',0/0},{'client_reputation',1.5},{'client_id',17},
    {'sensor_upgrade_id','  '},{'sensor_upgrade_id','?'},{'requires_lidar_slot',1},{'target_grade','wrong'},
    {'minimum_platform_level',1}}) do assert(not Q.reference(changed(basic,pair[1],pair[2])),pair[1]) end
assert(not Q.reference(changed(grade,'target_grade',J.null)))
assert(not Q.reference(changed(grade,'minimum_platform_level',-1)))
assert(not Q.reference(changed(grade,'target_grade',' ')))
assert(GSA.ledger==nil and GSA.progression==nil and GSA.quality==nil)
for k in pairs(Q) do assert(k=='reference') end
print('GSA_MTA_ORIGINAL_SENSOR_QUOTES_PASS 22')
