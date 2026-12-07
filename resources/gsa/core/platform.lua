-- Pure MMS platform geometry and distance scheduler; engine truth is acquisition-only.
local P={}
GSA.platform=P
local S=GSA.science
P.profiles={
    handheld={lever={0,0,1},yaw=0,spacing=2},
    bicycle={lever={0.25,0,0.65},yaw=math.pi/2,spacing=2},
    car={lever={0.30,0,1.15},yaw=math.pi/2,spacing=3}
}
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function norm(a) return math.sqrt(dot(a,a)) end
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function vec(a) return type(a)=='table' and #a==3 and finite(a[1]) and finite(a[2]) and finite(a[3]) end
-- Heading is a mathematical azimuth clockwise from north, radians.
-- Body axes forward,left,up; camera axes right,down,forward.
function P.pose(position,heading,profile)
    assert(vec(position) and finite(heading) and profile and vec(profile.lever) and finite(profile.yaw),'invalid platform pose')
    local sh,ch=math.sin(heading),math.cos(heading)
    local forward={sh,ch,0};local left={-ch,sh,0}
    local l=profile.lever
    local origin=S.add(position,S.add(S.scale(forward,l[1]),S.add(S.scale(left,l[2]),{0,0,l[3]})))
    local a=heading-profile.yaw
    return {origin=origin,heading=a}
end
-- MTA reports degrees in the requested intrinsic Z-X-Y order. At zero
-- attitude, vehicle XYZ is right/forward/up and the camera is right/down/forward.
function P.body_rotation(rx,ry,rz)
    if not finite(rx) or not finite(ry) or not finite(rz) then return nil,'attitude_unavailable' end
    local x,y,z=math.rad(rx)/2,math.rad(ry)/2,math.rad(rz)/2
    local qx={math.sin(x),0,0,math.cos(x)}
    local qy={0,math.sin(y),0,math.cos(y)}
    local qz={0,0,math.sin(z),math.cos(z)}
    return S.compose_rotation(qz,S.compose_rotation(qx,qy))
end
local function rpyQuat(r,p,y)
    local rx,py,yz=0.5*r,0.5*p,0.5*y
    local qx={math.sin(rx),0,0,math.cos(rx)}
    local qy={0,math.sin(py),0,math.cos(py)}
    local qz={0,0,math.sin(yz),math.cos(yz)}
    return S.compose_rotation(qz,S.compose_rotation(qy,qx))
end
function P.nominal_camera_to_body(profile)
    local yaw=profile.yaw/2
    local mountYaw={0,0,math.sin(yaw),math.cos(yaw)}
    return S.compose_rotation(mountYaw,{-math.sqrt(0.5),0,0,math.sqrt(0.5)})
end
function P.pose_from_body(position,body,profile,mount_adjustment)
    assert(vec(position) and profile and vec(profile.lever) and finite(profile.yaw),'invalid platform pose')
    local cameraToBody=P.nominal_camera_to_body(profile)
    local lever=profile.lever
    local bodyLever={-lever[2],lever[1],lever[3]}
    if mount_adjustment then
        local dl=mount_adjustment.lever_delta_m
        if dl then bodyLever={bodyLever[1]+dl[1],bodyLever[2]+dl[2],bodyLever[3]+dl[3]} end
        local br=mount_adjustment.boresight_rpy_rad
        if br then cameraToBody=S.compose_rotation(rpyQuat(br[1],br[2],br[3]),cameraToBody) end
    end
    return {origin=S.add(position,S.rotate(body,bodyLever)),
        camera_to_enu_xyzw=S.compose_rotation(body,cameraToBody)}
end
function P.vehicle_pose(position,rx,ry,rz,profile,mount_adjustment)
    local body,err=P.body_rotation(rx,ry,rz)
    if not body then return nil,err end
    return P.pose_from_body(position,body,profile,mount_adjustment)
end

function P.to_camera(pose,v)
    local q=pose.camera_to_enu_xyzw
    if q then return S.rotate({-q[1],-q[2],-q[3],q[4]},v) end
    local a=pose.heading or 0
    local sh,ch=math.sin(a),math.cos(a)
    return {ch*v[1]-sh*v[2],-v[3],sh*v[1]+ch*v[2]}
end
function P.project(k,pose,target)
    return GSA.camera.project(k,P.to_camera(pose,S.sub(target,pose.origin)))
end
function P.ray(k,pose,pixel)
    local d,reason=GSA.camera.ray(k,pixel)
    if not d then return nil,reason end
    if pose.camera_to_enu_xyzw then
        return {origin=pose.origin,direction=S.rotate(pose.camera_to_enu_xyzw,d)}
    end
    local a=pose.heading or 0
    local sh,ch=math.sin(a),math.cos(a)
    return {origin=pose.origin,direction={ch*d[1]+sh*d[3],-sh*d[1]+ch*d[3],-d[2]}}
end
-- A sampled-distance trigger, not a synthetic interpolation of past camera poses.
-- Gaps, teleports, platform switches reset the accumulated baseline.
function P.step(state,sample,spacing)
    assert(vec(sample.position) and finite(sample.time_ms) and spacing>0)
    local previous=state.previous
    state.previous=sample
    if not previous or previous.key~=sample.key or sample.time_ms<=previous.time_ms or sample.time_ms-previous.time_ms>1000 then
        state.distance=0;return false,'reset'
    end
    local d=norm(S.sub(sample.position,previous.position))
    if d>20 then state.distance=0;return false,'discontinuity' end
    state.distance=(state.distance or 0)+d
    if state.distance>=spacing then
        state.distance=0;return true
    end
    return false
end
