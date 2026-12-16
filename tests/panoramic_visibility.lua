local dir=assert(arg[1],'resource path required')
for _,script in ipairs({'codec','science','camera','panoramic_visibility'}) do
    dofile(dir..'/core/'..script..'.lua')
end
local C,V=GSA.camera,GSA.panoramic_visibility
local base={position_enu_m={0,0,100},body_to_map_xyzw={0,0,0,1},
    time_s=40500,velocity_enu_mps={0,0,0}}
local rig=assert(C.panoramic_exposure('car',base,base,false))
local candidate={id='witness',class='traffic_sign',center_enu_m={16.5,0,101.75},
    size_enu_m={1,1,1},tags={'bus_stop','privacy_review'}}
local rays={}
local function clear_three(origin,hit,target)
    assert(target=='witness' and origin[3]==101.75 and hit[1]==16)
    rays[#rays+1]=hit
    return #rays>3
end
local r=V.evaluate(rig.faces[1],{candidate},clear_three)
assert(#r==1 and #rays==5 and r[1].visible_sample_rays==3 and r[1].total_sample_rays==5)
assert(r[1].target_id=='witness' and r[1].requires_privacy_review and r[1].min_projected_dimension_px==16)
assert(r[1].center_px[1]==256 and r[1].center_px[2]==256)
assert(r[1].bounds_px[1]==248 and r[1].bounds_px[2]==248 and r[1].bounds_px[3]==264 and r[1].bounds_px[4]==264)
assert(r[1].depth==nil and r[1].center_enu_m==nil and r[1].valid==nil and r[1].quality==nil)
local calls=0
assert(#V.evaluate(rig.faces[1],{candidate},function()
    calls=calls+1; return calls>2
end)==0 and calls==5)
local function occluded_unknown() return nil end
local function clear() return false end
assert(#V.evaluate(rig.faces[1],{candidate},occluded_unknown)==0)
assert(not pcall(V.evaluate,rig.faces[1],{candidate}))
candidate.center_enu_m[1]=16.501
assert(#V.evaluate(rig.faces[1],{candidate},clear)==0)
candidate.center_enu_m[1]=120.001
assert(#V.evaluate(rig.faces[1],{candidate},clear)==0)
candidate.center_enu_m[1]=16.5
assert(#V.evaluate(rig.faces[3],{candidate},clear)==0)
candidate.tags={'ground'}
assert(#V.evaluate(rig.faces[1],{candidate},clear)==0)
-- A right-side sign on an eastbound vehicle lands on its right face,
-- never the front face or on the opposite side of the roof.
candidate.tags={'bus_stop'}
candidate.center_enu_m={0,-10.5,101.75}
local right=V.evaluate(rig.faces[2],{candidate},clear)
assert(#right==1 and right[1].min_projected_dimension_px>=25 and not right[1].requires_privacy_review)
assert(#V.evaluate(rig.faces[1],{candidate},clear)==0 and #V.evaluate(rig.faces[4],{candidate},clear)==0)
print('GSA_MTA_PANORAMIC_VISIBILITY_PASS: three of five rays, 16 px, depth limits, privacy marker and no truth leakage')
