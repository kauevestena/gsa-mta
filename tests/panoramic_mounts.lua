local root=assert(arg[1],'resource path required')
dofile(root..'/core/codec.lua')
dofile(root..'/core/science.lua')
dofile(root..'/core/camera.lua')
local C,S=GSA.camera,GSA.science
local function near(a,b) assert(math.abs(a-b)<1e-9,tostring(a)..' != '..tostring(b)) end
local function vnear(a,b) for i=1,3 do near(a[i],b[i]) end end
-- FLU expectations are independent of the implementation's quaternion products.
-- Each row is forward (optical Z), image right (X), and image down (Y).
local axes={
    {'front',{1,0,0},{0,-1,0},{0,0,-1}},
    {'right',{0,-1,0},{-1,0,0},{0,0,-1}},
    {'back',{-1,0,0},{0,1,0},{0,0,-1}},
    {'left',{0,1,0},{1,0,0},{0,0,-1}},
    {'up',{0,0,1},{0,-1,0},{1,0,0}},
    {'down',{0,0,-1},{0,-1,0},{-1,0,0}}
}
local locations={car={1.75,512,120},kombi={2.25,512,120},pickup={2.10,512,120},van={2.55,1024,140}}
for platform,expected in pairs(locations) do
    local faces=assert(C.panoramic_rig(platform))
    assert(#faces==6)
    for i,f in ipairs(faces) do
        local a=axes[i]
        assert(f.face==a[1] and f.id=='camera-360-'..a[1])
        assert(f.rate_hz==2 and f.range_m==expected[3])
        near(f.day_exposure_s,1/500);near(f.night_exposure_s,1/60);near(f.readout_s,0.010)
        assert(f.thumbnail_width==256 and f.thumbnail_height==144)
        local k,q=f.intrinsics,f.sensor_to_body_xyzw
        assert(k.width==expected[2] and k.height==expected[2])
        assert(k.fx==k.width/2 and k.fy==k.height/2 and k.cx==k.fx and k.cy==k.fy)
        vnear(f.lever_arm_body_m,{0,0,expected[1]})
        vnear(S.rotate(q,{0,0,1}),a[2])
        vnear(S.rotate(q,{1,0,0}),a[3])
        vnear(S.rotate(q,{0,1,0}),a[4])
        -- Noncommuting body roll: (forward,left,up) -> (east,up,-north).
        local h=math.sqrt(0.5)
        local pose={
            trajectory={{time_s=12,position_enu_m={500000,7400000,100},body_to_map_xyzw={h,0,0,h}}},
            estimated_time_offset_s=0, lever_arm_body_m=f.lever_arm_body_m, sensor_to_body_xyzw=q
        }
        local ray=assert(C.map_ray(k,{k.cx,k.cy},pose,12))
        vnear(ray.origin,{500000,7400000-expected[1],100})
        vnear(ray.direction,{a[2][1],-a[2][3],a[2][2]})
    end
    faces[1].intrinsics.width=0;faces[1].lever_arm_body_m[3]=0
    assert(faces[2].intrinsics.width==expected[2] and faces[2].lever_arm_body_m[3]==expected[1])
    assert(C.panoramic_rig(platform)[1].intrinsics.width==expected[2])
end
local missing,reason=C.panoramic_rig('bicycle')
assert(not missing and reason=='unknown_panoramic_platform')
print('GSA_MTA_PANORAMIC_MOUNTS_PASS: 24 profiles, 72 body axes, 24 ENU rays')
