-- MMS camera geometry. No engine API, scene depth, or reference targets.
GSA=GSA or {}
local C={}
GSA.camera=C
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function vector(v,n)
    if type(v)~='table' or #v~=n then return false end
    for i=1,n do if not finite(v[i]) then return false end end
    return true
end
local function dot(a,b) local v=0; for i=1,#a do v=v+a[i]*b[i] end;return v end
local function norm(a) return math.sqrt(dot(a,a)) end
local function unit(a) local n=norm(a);if not finite(n) or n<=1e-12 then return nil end;return {a[1]/n,a[2]/n,a[3]/n} end
local function intrinsics(k)
    return type(k)=='table' and finite(k.fx) and k.fx>0 and finite(k.fy) and k.fy>0 and finite(k.cx) and finite(k.cy)
        and finite(k.width) and k.width>0 and finite(k.height) and k.height>0 and finite(k.k1 or 0) and finite(k.k2 or 0)
end
local function radial(k,r2) return 1+(k.k1 or 0)*r2+(k.k2 or 0)*r2*r2 end
function C.project(k,p)
    if not intrinsics(k) or not vector(p,3) then return nil,'invalid_input' end
    if p[3]<=0 then return nil,'behind_camera' end
    local x,y=p[1]/p[3],p[2]/p[3];local s=radial(k,x*x+y*y)
    local u,v=k.fx*x*s+k.cx,k.fy*y*s+k.cy
    if not finite(u) or not finite(v) or s<=0 then return nil,'invalid_projection' end
    if u<0 or u>=k.width or v<0 or v>=k.height then return nil,'outside_image' end
    return {u,v}
end
-- Original GSA panoramic roof rig. Order is fixed; each result owns its
-- intrinsics and mount so a caller cannot alter the next sweep.
local half=math.sqrt(0.5)
local face_layout={
    {'front',{0,0,0,1}}, {'right',{0,0,-half,half}}, {'back',{0,0,1,0}},
    {'left',{0,0,half,half}}, {'up',{0,-half,0,half}}, {'down',{0,half,0,half}}
}
local roof_heights={car=1.75,kombi=2.25,pickup=2.10,van=2.55}
local forward_optical_to_body={-0.5,0.5,-0.5,0.5}
function C.panoramic_rig(platform)
    local z=roof_heights[platform]
    if not z then return nil,'unknown_panoramic_platform' end
    local px,range=512,120
    if platform=='van' then px,range=1024,140 end
    local faces={}
    for i,face in ipairs(face_layout) do
        faces[i]={
            face=face[1], id='camera-360-'..face[1], rate_hz=2, range_m=range,
            intrinsics={width=px,height=px,fx=px/2,fy=px/2,cx=px/2,cy=px/2},
            day_exposure_s=1/500, night_exposure_s=1/60, readout_s=0.010,
            thumbnail_width=256, thumbnail_height=144,
            lever_arm_body_m={0,0,z},
            sensor_to_body_xyzw=GSA.science.compose_rotation(face[2],forward_optical_to_body)
        }
    end
    return faces
end

-- Original HIST-05 capture holds each true body orientation through one
-- short exposure, moving the roof pivot with the true ENU velocity. The
-- estimated navigation pose is copied separately for later reconstruction.
-- This produces capture inputs only, never imagery, QC or navigation state.
function C.panoramic_exposure(platform,physical,estimated,night)
    local rig,reason=C.panoramic_rig(platform)
    if not rig then return nil,reason end
    local function unit_rotation(q)
        return vector(q,4) and math.abs(dot(q,q)-1)<=1e-6
    end
    local function pose(p)
        return type(p)=='table' and vector(p.position_enu_m,3) and unit_rotation(p.body_to_map_xyzw)
    end
    if not pose(physical) or not pose(estimated) or not vector(physical.velocity_enu_mps,3)
        or not finite(physical.time_s) or physical.time_s<0 or type(night)~='boolean' then
        return nil,'invalid_panoramic_pose'
    end
    local S=GSA.science
    local t=physical.time_s
    local nav={time_s=t,position_enu_m={estimated.position_enu_m[1],estimated.position_enu_m[2],estimated.position_enu_m[3]},
        body_to_map_xyzw={estimated.body_to_map_xyzw[1],estimated.body_to_map_xyzw[2],
            estimated.body_to_map_xyzw[3],estimated.body_to_map_xyzw[4]}}
    for _,face in ipairs(rig) do
        local q=S.compose_rotation(physical.body_to_map_xyzw,face.sensor_to_body_xyzw)
        local roof=S.rotate(physical.body_to_map_xyzw,face.lever_arm_body_m)
        local function optical_pose(dt)
            local body=S.add(physical.position_enu_m,S.scale(physical.velocity_enu_mps,dt))
            return {time_s=t+dt,position_enu_m=S.add(body,roof),
                camera_to_map_xyzw={q[1],q[2],q[3],q[4]}}
        end
        local duration=night and face.night_exposure_s or face.day_exposure_s
        face.exposure_s=duration
        face.true_start=optical_pose(0)
        face.true_exposure_end=optical_pose(duration)
        face.true_readout_end=optical_pose(face.readout_s)
    end
    return {estimated_body_pose=nav,faces=rig}
end

-- Invert radial distortion on a locally monotonic branch by Newton iteration.
function C.ray(k,pixel)
    if not intrinsics(k) or not vector(pixel,2) then return nil,'invalid_input' end
    if pixel[1]<0 or pixel[1]>=k.width or pixel[2]<0 or pixel[2]>=k.height then return nil,'outside_image' end
    local x,y=(pixel[1]-k.cx)/k.fx,(pixel[2]-k.cy)/k.fy
    local rd=math.sqrt(x*x+y*y)
    if rd==0 then return {0,0,1} end
    local ru=rd
    for i=1,40 do
        local r2=ru*ru
        local derivative=1+3*(k.k1 or 0)*r2+5*(k.k2 or 0)*r2*r2
        if not finite(derivative) or derivative<=1e-12 then return nil,'radial_inverse_invalid' end
        local residual=ru*radial(k,r2)-rd
        if math.abs(residual)<=1e-12 then return unit({x*ru/rd,y*ru/rd,1}) end
        ru=ru-residual/derivative
        if not finite(ru) or ru<0 then return nil,'radial_inverse_invalid' end
    end
    return nil,'radial_inverse_nonconvergent'
end
-- Convert camera ray to map frame using the existing estimated-pose service.
function C.map_ray(k,pixel,pose,sensor_time)
    local d,reason=C.ray(k,pixel);if not d then return nil,reason end
    if type(pose)~='table' then return nil,'invalid_mount' end
    local function transform(point)
        return GSA.science.transform({
            trajectory=pose.trajectory,estimated_time_offset_s=pose.estimated_time_offset_s,
            lever_arm_body_m=pose.lever_arm_body_m,sensor_to_body_xyzw=pose.sensor_to_body_xyzw,
            sensor_point_m=point
        },sensor_time)
    end
    local o,err=transform({0,0,0});if not o then return nil,err end
    -- Avoid subtracting two large absolute ENU positions for ray rotation:
    -- the existing transform can run on an origin-relative trajectory.
    local localPose={}
    for i,p in ipairs(pose.trajectory) do
        localPose[i]={time_s=p.time_s,position_enu_m={0,0,0},body_to_map_xyzw=p.body_to_map_xyzw}
    end
    local function rotated(point)
        return GSA.science.transform({trajectory=localPose,estimated_time_offset_s=pose.estimated_time_offset_s,
            lever_arm_body_m={0,0,0},sensor_to_body_xyzw=pose.sensor_to_body_xyzw,sensor_point_m=point},sensor_time)
    end
    local direction,why=rotated(d)
    if not direction then return nil,why end
    direction=unit(direction)
    if not direction then return nil,'invalid_direction' end
    return {origin=o,direction=direction}
end
-- Closest approach of two measured rays. Return midpoint and ray separation.
-- Origins may be large absolute ENU; solve using their relative baseline.
function C.triangulate(a,b,max_ray_distance_m)
    if type(a)~='table' or type(b)~='table' or not vector(a.origin,3) or not vector(b.origin,3)
        or not vector(a.direction,3) or not vector(b.direction,3) then return nil,'invalid_input' end
    if max_ray_distance_m~=nil and (type(max_ray_distance_m)~='number' or max_ray_distance_m<=0
        or max_ray_distance_m~=max_ray_distance_m or max_ray_distance_m==math.huge) then
        return nil,'invalid_ray_range'
    end
    local u,v=unit(a.direction),unit(b.direction)
    if not u or not v then return nil,'invalid_direction' end
    local w=GSA.science.sub(b.origin,a.origin)
    if norm(w)<=1e-9 then return nil,'coincident_views' end
    local c=math.max(-1,math.min(1,dot(u,v)))
    local angle=math.acos(math.abs(c))
    if angle<5*math.pi/180 then return nil,'insufficient_parallax' end
    local d,e=dot(u,w),dot(v,w);local den=1-c*c
    local s,t=(d-c*e)/den,(c*d-e)/den
    if s<=0 or t<=0 then return nil,'behind_ray' end
    -- Optional domain bound on the two closest-point ray parameters;
    -- the shared generic kernel remains unbounded by default.
    if max_ray_distance_m and (s>max_ray_distance_m or t>max_ray_distance_m) then
        return nil,'reference_ray_range_exceeded'
    end
    local pa,pb=GSA.science.scale(u,s),GSA.science.add(w,GSA.science.scale(v,t))
    local gap=norm(GSA.science.sub(pa,pb))
    return {enu_m=GSA.science.add(a.origin,GSA.science.scale(GSA.science.add(pa,pb),0.5)),
        ray_separation_m=gap,convergence_rad=angle}
end
