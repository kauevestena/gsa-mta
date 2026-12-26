local resource,source=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/original_territory_zones.lua')
dofile(resource..'/core/original_territory_survey_context.lua')
local file=assert(io.open(source,'rb'))
local data=GSA.codec.decode(file:read('*a'));file:close()
assert(data.scope=='original_territory_survey_context_reference_only')
assert(data.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a' and data.source.blob=='5541f92d766a5f6a7485dcb22b16a40527af2a10')
local context=GSA.originalTerritorySurveyContext
local existing=assert(GSA.originalTerritoryZones.planning({'old_center','port','waterfront','hills','serra'}))
assert(#existing==13 and #data.zones==13)
local named,nonzero=0,0
for i,expected in ipairs(data.zones) do
    assert(existing[i].zone_id==expected.zone_id)
    local row=assert(context.find(expected.zone_id))
    assert(row.zone_id==expected.zone_id and #row.benchmark_ids==#expected.benchmark_ids)
    for j,id in ipairs(expected.benchmark_ids) do assert(row.benchmark_ids[j]==id);named=named+1 end
    local offset=row.synthetic_gnss_offset_enu_m
    for j=1,3 do assert(offset[j]==expected.synthetic_gnss_offset_enu_m[j]) end
    if offset[1]~=0 or offset[2]~=0 or offset[3]~=0 then nonzero=nonzero+1 end
    row.benchmark_ids[1]='changed';offset[1]=999
    local again=assert(context.find(expected.zone_id))
    assert(again.benchmark_ids[1]==expected.benchmark_ids[1] and again.synthetic_gnss_offset_enu_m[1]==expected.synthetic_gnss_offset_enu_m[1])
end
assert(named==14 and nonzero==3)
assert(context.find('unknown')==nil and context.find(nil)==nil and context.find(123)==nil)
print('GSA_MTA_ORIGINAL_TERRITORY_SURVEY_CONTEXT_PASS 13 14 3')
