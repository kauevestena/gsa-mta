local dir=assert(arg[1],'resource path required')
for _,script in ipairs({'codec','science','camera'}) do dofile(dir..'/core/'..script..'.lua') end
local C,S=GSA.camera,GSA.science
local function near(a,b) assert(math.abs(a-b)<2e-9,tostring(a)..' ~= '..tostring(b)) end
local function vnear(a,b) for i=1,3 do near(a[i],b[i]) end end
local h=math.sqrt(.5)
local physical={time_s=40567,position_enu_m={500906,7400912,100},body_to_map_xyzw={h,0,0,h},
    velocity_enu_mps={2.5,6.0,-0.5}}
local nav={position_enu_m={500903,7400916,101},body_to_map_xyzw={0,0,0,1}}
local forward={{1,0,0},{0,0,-1},{-1,0,0},{0,0,1},{0,-1,0},{0,1,0}}
for _,night in ipairs({false,true}) do
    local result=assert(C.panoramic_exposure('kombi',physical,nav,night))
    local duration=night and 1/60 or 1/500
    assert(#result.faces==6)
    near(result.estimated_body_pose.time_s,40567)
    vnear(result.estimated_body_pose.position_enu_m,{500903,7400916,101})
    vnear(S.rotate(result.estimated_body_pose.body_to_map_xyzw,{0,0,1}),{0,0,1})
    for i,face in ipairs(result.faces) do
        near(face.exposure_s,duration)
        local events={{face.true_start,0},{face.true_exposure_end,duration},{face.true_readout_end,0.010}}
        for _,stage in ipairs(events) do
            local p,dt=stage[1],stage[2]
            near(p.time_s,40567+dt)
            vnear(p.position_enu_m,{500906+2.5*dt,7400912+6*dt-2.25,100-0.5*dt})
            vnear(S.rotate(p.camera_to_map_xyzw,{0,0,1}),forward[i])
        end
    end
    result.faces[1].true_start.camera_to_map_xyzw[1]=0
    vnear(S.rotate(result.faces[1].true_readout_end.camera_to_map_xyzw,{0,0,1}),forward[1])
    result.estimated_body_pose.position_enu_m[1]=0
    assert(nav.position_enu_m[1]==500903)
end
assert(not C.panoramic_exposure('bicycle',physical,nav,false))
assert(not C.panoramic_exposure('kombi',physical,nil,false))
assert(not C.panoramic_exposure('kombi',physical,nav,0))
physical.velocity_enu_mps[1]=0/0
assert(not C.panoramic_exposure('kombi',physical,nav,false))
print('GSA_MTA_PANORAMIC_EXPOSURE_PASS: day and night six-face motion, independent readout and distinct navigation estimate')
