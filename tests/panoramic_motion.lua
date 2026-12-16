local dir=assert(arg[1],'resource path required')
for _,script in ipairs({'codec','science','camera','panoramic_visibility'}) do
    dofile(dir..'/core/'..script..'.lua')
end
local C,V=GSA.camera,GSA.panoramic_visibility
local base={position_enu_m={0,0,100},body_to_map_xyzw={0,0,0,1},
    time_s=40500,velocity_enu_mps={0,6,0}}
local near=function(a,b) assert(math.abs(a-b)<1e-9,tostring(a)..' ~= '..tostring(b)) end
local targets={
    {id='quarter',class='traffic_sign',center_enu_m={10,0,104.31},size_enu_m={1,1,1},tags={}},
    {id='three_quarter',class='traffic_sign',center_enu_m={10,0,99.19},size_enu_m={1,1,1},tags={}}
}
local function clear() return false end
local function face_for(night)
    local face=assert(C.panoramic_exposure('car',base,base,night)).faces[1]
    -- Analytic fixture optics, not a change to the original production rig.
    face.intrinsics={width=1024,height=1024,fx=1000,fy=1000,cx=512,cy=512}
    return face
end
local day,night=face_for(false),face_for(true)
assert(day.true_exposure_end.time_s<day.true_readout_end.time_s)
assert(night.true_exposure_end.time_s>night.true_readout_end.time_s)
for i,face in ipairs({day,night}) do
    local result,blur=V.evaluate(face,targets,clear)
    assert(#result==2)
    near(result[1].center_px[2],256); near(result[2].center_px[2],768)
    near(result[1].rolling_shutter_shift_px,1.5);near(result[2].rolling_shutter_shift_px,4.5)
    near(blur,i==1 and 1.2 or 10.0)
    local none,nominal=V.evaluate(face,{},clear)
    assert(#none==0);near(nominal,blur)
end
-- A subsequent frame with zero true motion cannot inherit either diagnostic.
base.velocity_enu_mps={0,0,0}
local still,zero=V.evaluate(face_for(true),targets,clear)
near(zero,0);near(still[1].rolling_shutter_shift_px,0);near(still[2].rolling_shutter_shift_px,0)
print('GSA_MTA_PANORAMIC_MOTION_PASS: day/night blur 1.2/10 px, row shifts 1.5/4.5 px and zero-motion control')
