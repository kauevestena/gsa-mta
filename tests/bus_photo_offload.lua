GSA={}
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/bus_photo_offload.lua')
local f=assert(io.open('tests/fixtures/hist-05-original-photo-offload.json','rb'))
local fixture=GSA.codec.decode(f:read('*a'));f:close()
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #fixture.cases==13)
local function equal(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~='table' then return a==b end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local M=GSA.bus_photo_offload
for _,r in ipairs(fixture.cases) do
    local before=GSA.codec.encode(r)
    local result=assert(M.transition(r,r.custody_result))
    assert(equal(result,r.expected),r.id)
    assert(before==GSA.codec.encode(r),'transition modified input')
    if result.pending_transfer_completed then
        result.protected_sample_ids[1]='tampered'
        assert(before==GSA.codec.encode(r),'returned list aliases input')
    end
end
local r=fixture.cases[1]
assert(M.preflight(r)==true)
r.anchors[1].position_enu[1]=0/0
assert(select(2,M.transition(r,'Executed'))=='invalid_upload_location')
r.anchors[1].position_enu[1]=500000
r.remaining_autonomy_s=-1
assert(select(2,M.transition(r,'Executed'))=='invalid_offload_resources')
print('GSA_MTA_ORIGINAL_BUS_PHOTO_OFFLOAD_PASS 13')


-- Exact shared geometry cases, including high U and distant lane ends.
local f=assert(io.open('tests/fixtures/hist-05-original-upload-anchors.json','rb'))
local original=GSA.codec.decode(f:read('*a'));f:close()
local anchors=M.original_anchors()
assert(GSA.codec.encode(anchors)==GSA.codec.encode(original.anchors))
assert(#original.cases==11)
for _,row in ipairs(original.cases) do
    assert(M.near(row.position_enu,anchors)==row.near_original_anchor,row.id)
end
anchors[1].position_enu[1]=0
assert(M.original_anchors()[1].position_enu[1]==500232)
print('GSA_MTA_BUS_ORIGINAL_UPLOAD_ANCHORS_PASS 11')
