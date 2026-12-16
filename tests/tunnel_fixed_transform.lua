local root=assert(arg[1])
for _,m in ipairs({'codec','science','tunnel_pose','tunnel_slice','tunnel_capture','tunnel_surfaces','tunnel_returns','lidar'}) do
    if m=='lidar' then dofile(root..'/core/calibration.lua') end
    dofile(root..'/core/'..m..'.lua')
end
local S=GSA.science
local checked=0
for j=1,41 do
    local roll,pitch,yaw=j*.17,-j*.038,j*.094
    local q=GSA.calibration.rpy_to_quat(roll,pitch,yaw)
    local m=GSA.calibration.rpy_to_quat(-pitch,yaw,-roll)
    local p={position_enu_m={500700+j*1.3,7401820-1/j,100+j*.01},body_to_map_xyzw=q,time_s=j/60}
    local arm={j*.039,-j*.015,1+j*.055}
    local project=S.prepare_fixed_pose_transform(p,arm,m)
    for k=1,300 do
        local vector={math.sin(k*.07)*k/15,math.cos(k*.043)*k/19,(k-160)*.17}
        local baseline=assert(S.transform({trajectory={p},estimated_time_offset_s=0,lever_arm_body_m=arm,
            sensor_to_body_xyzw=m,sensor_point_m=vector},p.time_s))
        local got=project(vector)
        for axis=1,3 do assert(got[axis]==baseline[axis],'fixed path drifted from original point arithmetic') end
        checked=checked+1
    end
end
assert(checked==12300)
print('PASS HIST-06 fixed-pose transform: 12300 exact reference points')
