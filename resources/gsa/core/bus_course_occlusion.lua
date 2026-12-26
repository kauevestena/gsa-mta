-- Static server-owned modeled occlusion of the authored Bus Course solids.
-- These boxes reproduce the optional port geometry in course-layout.json.
-- Not native collision/streaming/traffic evidence and never a capture approval.
-- Original city callback: gsa@1f7aa32c804eb4b7e59c6071059f27b480e4560a
-- src/Gsa.Engine/World/SaoDatumCityScene.cs:1728-1742.
-- Shared reference: gsa-spec@d5f9eb5cb0677469a070a3f4c42109402dad8834
-- specs/original-camera-visibility.md (Original city raycast adapter).
-- Only static modeled hit/endpoint checks apply; no commerce-car oracle.
local M={}
GSA.bus_course_occlusion=M
local function finite(x)return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function vector(p)
    return type(p)=='table' and #p==3 and finite(p[1]) and finite(p[2]) and finite(p[3])
end
local function relative(p)return {p[1]-500900,p[2]-7400900,p[3]-100} end
local function box(id,low,high,target)return {id=id,low=low,high=high,target=target} end
function M.solids()
    local out={
        box('port_deck',{-8,-8,-.3},{8,238,0}),
        box('waterfront_deck',{8,-8,-.3},{238,8,0}),
    }
    for _,stop in ipairs(GSA.bus_lane.reference_stops()) do
        local c=relative(stop.center_enu_m)
        out[#out+1]=box(stop.id..':panel',{c[1]-.4,c[2]-.4,c[3]-.6},
            {c[1]+.4,c[2]+.4,c[3]+.6},stop.id)
        out[#out+1]=box(stop.id..':support',{c[1]-.045,c[2]-.045,c[3]-2},
            {c[1]+.045,c[2]+.045,c[3]-.6})
    end
    return out
end
-- First segment/closed-solid slab intersection, in the authored local
-- frame. The earliest hit is assessed by the original city callback's
-- semantic-target exemption and endpoint margin, not an infinite ray.
local function intersects(a,b,solid)
    local lo,hi=0,1
    for axis=1,3 do
        local d=b[axis]-a[axis]
        if d==0 then
            if a[axis]<solid.low[axis] or a[axis]>solid.high[axis] then return nil end
        else
            local p=(solid.low[axis]-a[axis])/d
            local q=(solid.high[axis]-a[axis])/d
            if p>q then p,q=q,p end
            lo,hi=math.max(lo,p),math.min(hi,q)
            if lo>hi then return nil end
        end
    end
    if hi>0 and lo<=1 then return lo end
end
function M.adapter()
    local solids=M.solids()
    local known={}
    for _,stop in ipairs(GSA.bus_lane.required_stop_ids()) do known[stop]=true end
    return function(origin,sample,target)
        if not vector(origin) or not vector(sample) or not known[target] then return nil end
        local a,b=relative(origin),relative(sample)
        if not vector(a) or not vector(b) then return nil end
        local d1,d2,d3=b[1]-a[1],b[2]-a[2],b[3]-a[3]
        local length2=d1*d1+d2*d2+d3*d3
        if not finite(length2) then return nil end
        -- Original city ray callback: negligible ray is clear, a first
        -- hit on the requested semantic target is clear, other hits
        -- must precede the endpoint by more than 10 mm to be blocking.
        if length2<1e-8 then return false end
        local nearest,hit
        for _,solid in ipairs(solids) do
            local t=intersects(a,b,solid)
            if t~=nil and (nearest==nil or t<nearest
                or (t==nearest and hit.target==target and solid.target~=target)) then
                nearest,hit=t,solid
            end
        end
        if not hit or hit.target==target then return false end
        local length=math.sqrt(length2)
        return nearest*length<length-.01
    end
end
-- Source-only prepared dynamic AABB reference, not an actor query.
-- Original gsa@1f7aa32c804eb4b7e59c6071059f27b480e4560a,
-- CityEarlyHazardsAndAutoCapture.cs:336-358, CameraVisibilityEvaluator.cs:168-196.
-- Shared gsa-spec@51f0feb4369095dbc3f5cc3d8aff16ccc54d8cd0.
-- The ordinary static Bus Course adapter above does not invoke this
-- function: no commerce or marathon actor positions are available there.
local function dynamic_entry(origin,direction,position,size,height)
    local lo,hi=0,math.huge
    for axis=1,3 do
        local c=position[axis]+(axis==3 and height or 0)
        local low,high=c-size[axis]*.5,c+size[axis]*.5
        local d=direction[axis]
        if math.abs(d)<1e-12 then
            if origin[axis]<low or origin[axis]>high then return nil end
        else
            local inv=1/d
            local a,b=(low-origin[axis])*inv,(high-origin[axis])*inv
            if a>b then a,b=b,a end
            lo,hi=math.max(lo,a),math.min(hi,b)
            if lo>hi then return nil end
        end
    end
    return lo
end
function M.dynamic_reference(origin,sample,car_positions,marathon)
    if not vector(origin) or not vector(sample) or type(car_positions)~='table'
        or car_positions==GSA.codec.null or (marathon~=nil and not vector(marathon)) then return nil end
    local n=0
    for k,v in pairs(car_positions) do
        if type(k)~='number' or k<1 or k%1~=0 or k>#car_positions or not vector(v) then return nil end
        n=n+1
    end
    if n~=#car_positions then return nil end
    local d={sample[1]-origin[1],sample[2]-origin[2],sample[3]-origin[3]}
    local length=math.sqrt(d[1]*d[1]+d[2]*d[2]+d[3]*d[3])
    if not finite(length) then return nil end
    if length<=.0001 then return false end
    local direction={d[1]/length,d[2]/length,d[3]/length}
    local function blocks(position,size,height)
        local hit=dynamic_entry(origin,direction,position,size,height)
        return hit~=nil and hit>.1 and hit<length-.1
    end
    for _,car in ipairs(car_positions) do
        if blocks(car,{4,1.9,1.55},.8) then return true end
    end
    return marathon~=nil and blocks(marathon,{3.2,3.2,1.8},.9) or false
end
return M
