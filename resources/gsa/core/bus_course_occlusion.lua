-- Static server-owned modeled occlusion of the authored Bus Course solids.
-- These boxes reproduce the optional port geometry in course-layout.json.
-- Not native collision/streaming/traffic evidence and never a capture approval.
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
-- Segment/closed solid slab intersection. Tangencies inside the finite
-- segment count; intersections strictly after the sample never do.
local function intersects(a,b,solid)
    local lo,hi=0,1
    for axis=1,3 do
        local d=b[axis]-a[axis]
        if d==0 then
            if a[axis]<solid.low[axis] or a[axis]>solid.high[axis] then return false end
        else
            local p=(solid.low[axis]-a[axis])/d
            local q=(solid.high[axis]-a[axis])/d
            if p>q then p,q=q,p end
            lo,hi=math.max(lo,p),math.min(hi,q)
            if lo>hi then return false end
        end
    end
    return hi>0 and lo<1
end
function M.adapter()
    local solids=M.solids()
    local known={}
    for _,stop in ipairs(GSA.bus_lane.required_stop_ids()) do known[stop]=true end
    return function(origin,sample,target)
        if not vector(origin) or not vector(sample) or not known[target] then return nil end
        local a,b=relative(origin),relative(sample)
        if not vector(a) or not vector(b) or (a[1]==b[1] and a[2]==b[2] and a[3]==b[3]) then return nil end
        for _,solid in ipairs(solids) do
            -- Only the sampled target panel is excluded, never adjacent
            -- panels/supports or the road. No client-supplied visibility.
            if solid.target~=target and intersects(a,b,solid) then return true end
        end
        return false
    end
end
return M
