-- Original prepared heading observations, not live heading, RNG or a new antenna solver.
GSA=GSA or {}
local H={}
GSA.originalHeadingReference=H
local profiles={[0]=3,[1]=2,[2]=1}
local function finite(x)
    return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge
end
local function wrap(x)
    local w=math.fmod(x,2*math.pi)
    if w>=math.pi then w=w-2*math.pi end
    if w< -math.pi then w=w+2*math.pi end
    return w
end
function H.observe_prepared(input)
    if type(input)~='table' or not finite(input.level) or not profiles[input.level]
        or not finite(input.prepared_true_heading_deg) or type(input.reliable)~='boolean' then return nil end
    if not input.reliable then
        return {available=false,measured_deg=GSA.codec.null,sigma_deg=GSA.codec.null,draws_consumed=0}
    end
    if not finite(input.prepared_standard_normal_draw) then return nil end
    local sigma=profiles[input.level]
    local m=wrap(math.rad(input.prepared_true_heading_deg))+math.rad(sigma)*input.prepared_standard_normal_draw
    if not finite(m) then return nil end
    return {available=true,measured_deg=math.deg(wrap(m)),sigma_deg=sigma,draws_consumed=1}
end
function H.availability_sequence(initial,reliable)
    if not finite(initial) or initial<0 or initial~=math.floor(initial) or initial>2147483647
        or type(reliable)~='table' or #reliable<1 or #reliable>10000 then return nil end
    local seq,draws={},0
    for i,v in ipairs(reliable) do
        if type(v)~='boolean' then return nil end
        seq[i]=initial+i-1
        if v then draws=draws+1 end
    end
    return {sequence=seq,independent_draws=draws}
end
