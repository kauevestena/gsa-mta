GSA={}
local out=assert(arg[1])
for _,name in ipairs({'codec','science','camera','panoramic_visibility','panoramic_quality','bus_lane','bus_reference_thumbnail','bus_reference_sweep'}) do
    dofile('resources/gsa/core/'..name..'.lua')
end
local J,M,R=GSA.codec,GSA.bus_reference_thumbnail,GSA.bus_reference_sweep
local file=assert(io.open('tests/fixtures/hist-05-reference-thumbnail.json','rb'))
local fixture=J.decode(file:read('*a'));file:close()
assert(fixture.width==256 and fixture.height==144 and #fixture.cases==5)
local function write(name,bytes)
    assert(#bytes==110592)
    local f=assert(io.open(out..'/'..name..'.rgb','wb'));assert(f:write(bytes));assert(f:close())
end
for _,case in ipairs(fixture.cases) do
    local features={}
    for _,rect in ipairs(case.bounds_px) do
        features[#features+1]={bounds_px=rect,requires_privacy_review=false}
    end
    local k={width=case.image_width,height=case.image_height}
    local bytes=assert(M.rasterize(k,features))
    assert(M.rasterize(k,features)==bytes)
    write(case.id,bytes)
end
local k={width=512,height=512}
assert(select(2,M.rasterize(k,{{bounds_px={1,2,3,4},requires_privacy_review=true}}))=='sensitive_or_unknown_reference_feature')
assert(select(2,M.rasterize(k,{{bounds_px={1,2,3,4}}}))=='sensitive_or_unknown_reference_feature')
assert(select(2,M.rasterize(k,{{bounds_px={3,2,1,4},requires_privacy_review=false}}))=='invalid_reference_bounds')
assert(select(2,M.rasterize(k,{{bounds_px={1,2,3,math.huge},requires_privacy_review=false}}))=='invalid_reference_bounds')
assert(select(2,M.rasterize({width=640,height=480},{}))=='invalid_reference_dimensions')
assert(select(2,M.rasterize(k,J.empty_object))=='invalid_reference_features')
local h=math.sqrt(.5)
local physical={time_s=36000,position_enu_m={500900,7401070,100},
    body_to_map_xyzw={0,0,-h,h},velocity_enu_mps={0,0,0}}
local nav={position_enu_m=physical.position_enu_m,body_to_map_xyzw=physical.body_to_map_xyzw}
local rows={}
for _,suffix in ipairs({'front','right','back','left','up','down'}) do
    rows['camera-360-'..suffix]={sun_angle_rad=math.pi/3,base_clipping_fraction=.02,lens_obstruction_fraction=0}
end
local function clear() return false end
local first=assert(R.observe('car',physical,nav,clear,rows))
assert(first.faces[4].technical_quality.passed)
local observed=assert(R.render_reference_thumbnail(first,'camera-360-left'))
assert(#observed==110592 and observed~=assert(M.rasterize(k,{})))
assert(R.render_reference_thumbnail(first,'camera-360-front')==M.rasterize(k,{}))
rows['camera-360-left'].sun_angle_rad=0
local glare=assert(R.observe('car',physical,nav,clear,rows))
assert(not glare.faces[4].technical_quality.passed)
assert(R.render_reference_thumbnail(glare,'camera-360-left')==observed)
assert(select(2,R.render_reference_thumbnail(first,'camera-360-unknown'))=='unknown_reference_face')
first.source='unverified_live'
assert(select(2,R.render_reference_thumbnail(first,'camera-360-left'))=='invalid_reference_observation')
print('GSA_MTA_BUS_REFERENCE_THUMBNAIL_PASS 5')
