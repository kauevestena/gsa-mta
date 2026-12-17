-- Original opaque Port tunnel pulse response, using a server-owned, replayable RNG.
-- This module does not configure a map, route, evidence custody or mission state.
GSA = GSA or {}
local R = {}
GSA.tunnel_returns = R

local base = 65536
local increment = {0x7c15,0x7f4a,0x79b9,0x9e37}
local mix_a = {0xe5b9,0x1ce4,0x476d,0xbf58}
local mix_b = {0x11eb,0x1331,0x49bb,0x94d0}
local function xor_fallback(a,b)
    local res, bit=0,1
    while a~=0 or b~=0 do
        if a%2 ~= b%2 then res=res+bit end
        a,b,bit=math.floor(a/2),math.floor(b/2),bit*2
    end
    return res
end
local xor = bitXor or (bit32 and bit32.bxor) or xor_fallback

local function xor_shift(a,shift)
    local result={}
    local offset=math.floor(shift/16)
    local within=shift%16
    local div=2^within
    for i=1,4 do
        local low=a[i+offset] or 0
        local upper=a[i+offset+1] or 0
        result[i]=xor(a[i],math.floor(low/div)+(upper%div)*(base/div))
    end
    return result
end

local function multiply(a,b)
    local result,carry={},0
    for i=1,4 do
        local sum=carry
        for j=1,i do sum=sum+a[j]*b[i-j+1] end
        result[i]=sum%base
        carry=math.floor(sum/base)
    end
    return result
end

-- Four 16-bit limbs retain unsigned 64-bit arithmetic on native Lua 5.1
-- without ever asking its double precision number to store a 64-bit word.
function R.random(seed)
    seed=seed or 20261115
    assert(type(seed)=='number' and seed>=0 and seed<2^53 and seed%1==0,'invalid LiDAR random seed')
    local state={}
    for i=1,4 do state[i]=seed%base; seed=math.floor(seed/base) end
    local spare
    local rng={}
    function rng:uniform()
        local carry=0
        for i=1,4 do
            local sum=state[i]+increment[i]+carry
            state[i]=sum%base
            carry=math.floor(sum/base)
        end
        local v=multiply(xor_shift(state,30),mix_a)
        v=multiply(xor_shift(v,27),mix_b)
        v=xor_shift(v,31)
        local upper52=v[4]*2^36+v[3]*2^20+v[2]*16+math.floor(v[1]/4096)
        return (upper52+0.5)/2^52
    end
    function rng:normal()
        if spare~=nil then local v=spare; spare=nil; return v end
        local radius=math.sqrt(-2*math.log(self:uniform()))
        local angle=2*math.pi*self:uniform()
        spare=radius*math.sin(angle)
        return radius*math.cos(angle)
    end
    return rng
end

local function rounded_probability(prob)
    local value=prob*10000
    local floor=math.floor(value)
    local part=value-floor
    if part>0.5 or (part==0.5 and floor%2~=0) then floor=floor+1 end
    return floor/10000
end

-- Original opaque concrete response, with the geometry limit kept independent
-- of effective range for the detector, noise and rain.
function R.opaque_sampler(cast,rng)
    rng=rng or R.random()
    return function(src,dir,nominal_range_m,ray_limit_m,sigma_m,rain)
        local range=nominal_range_m*(rain and 0.8 or 1)
        if rain and rng:uniform()<0.02 then
            return {{range_m=math.max(0.5,rng:uniform()*range*0.95),
                number=1,total=1,intensity=0.15,rain=true}}
        end
        if range<=0.01 then return {} end
        local hit=cast(src,dir,math.min(range,ray_limit_m))
        if not hit then return {} end
        -- The original City raycaster's unregistered deck/tunnel boxes use
        -- the opaque concrete fallback, not the corresponding paint color.
        local n=hit.normal_enu
        local incidence=math.abs((dir[1]*n[1]+dir[2]*n[2]+dir[3]*n[3])/
            math.sqrt(dir[1]^2+dir[2]^2+dir[3]^2))
        local prob=0.90*math.max(0.1,math.min(1,incidence))
        if rng:uniform()>prob then return {} end
        local observed=math.max(0.05,math.min(range,hit.distance_m+rng:normal()*sigma_m))
        return {{range_m=observed,intensity=rounded_probability(prob),number=1,total=1,rain=false}}
    end
end

-- Keep the original tunnel callback and its uncapped geometry path unchanged.
function R.sampler(rng)
    local pulse=R.opaque_sampler(GSA.tunnel_surfaces.cast,rng)
    return function(src,dir,nominal_range_m,sigma_m,rain)
        return pulse(src,dir,nominal_range_m,nominal_range_m,sigma_m,rain)
    end
end
