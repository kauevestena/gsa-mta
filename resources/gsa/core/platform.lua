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
function P.project(k,pose,target)
    local d=S.sub(target,pose.origin)
    local sh,ch=math.sin(pose.heading),math.cos(pose.heading)
    return GSA.camera.project(k,{ch*d[1]-sh*d[2],-d[3],sh*d[1]+ch*d[2]})
end
function P.ray(k,pose,pixel)
    local d,reason=GSA.camera.ray(k,pixel)
    if not d then return nil,reason end
    local sh,ch=math.sin(pose.heading),math.cos(pose.heading)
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
