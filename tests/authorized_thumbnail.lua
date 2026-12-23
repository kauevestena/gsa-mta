GSA={}
dofile('resources/gsa/core/codec.lua')
dofile('resources/gsa/core/authorized_thumbnail.lua')
local J,M=GSA.codec,GSA.authorized_thumbnail
local W,H=256,144
local parts={}
for i=0,W*H-1 do parts[#parts+1]=string.char(i%251,math.floor(i/251)%251,(3*i)%251) end
local raw=table.concat(parts)
local source=raw
local mask=string.char(32,32,32)
local rects={{50.1,50.1,55.1,55.1},{53,53,59,59},{1279,719,1279,719},
    {-10,-10,0,0},{1300,730,1310,740}}
local expected={}
local function clamp(v,max)return math.max(0,math.min(v,max))end
for _,r in ipairs(rects) do
    for y=clamp(math.floor(r[2]*.2),H-1),clamp(math.ceil(r[4]*.2),H-1) do
        for x=clamp(math.floor(r[1]*.2),W-1),clamp(math.ceil(r[3]*.2),W-1) do expected[y*W+x]=true end
    end
end
local got=assert(M.rasterize(raw,1280,720,rects))
for i=0,W*H-1 do
    assert(got:sub(3*i+1,3*i+3)==(expected[i] and mask or raw:sub(3*i+1,3*i+3)))
end
assert(raw==source and #got==#raw)
assert(M.rasterize(raw,1280,720,rects)==got and M.rasterize(got,1280,720,rects)==got)
assert(M.rasterize(raw,1280,720,{})==raw)
assert(select(2,M.rasterize(raw:sub(2),1280,720,rects))=='invalid_thumbnail')
assert(select(2,M.rasterize(raw,0,720,rects))=='invalid_source_dimensions')
assert(select(2,M.rasterize(raw,1280,720,J.empty_object))=='invalid_authorized_regions')
assert(select(2,M.rasterize(raw,1280,720,{{1,2,0,4}}))=='invalid_authorized_region')
assert(select(2,M.rasterize(raw,1280,720,{{1,2,3,math.huge}}))=='invalid_authorized_region')
assert(select(2,M.rasterize(raw,1280,720,{{1,2,3}}))=='invalid_authorized_region')
print('GSA_MTA_AUTHORIZED_THUMBNAIL_CORE_PASS 9')
