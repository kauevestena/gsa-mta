-- Original cell-local bias examples and deterministic offline city replay; no live receiver state.
GSA=GSA or {}
local A={}
GSA.originalCellMultipathReference=A
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
function A.evaluate(row,u)
    local null=GSA.codec.null
    if type(row)~='table' or type(row.seed_hex)~='string' or #row.seed_hex~=16
        or not row.seed_hex:match('^[0-9a-f]+$') or type(row.cell_id)~='string'
        or not row.cell_id:match('%S') or not finite(row.amplitude_m) or row.amplitude_m<0
        or not finite(row.facade_factor) or row.facade_factor<1 then
        return {accepted=false,multipath_enu_m=null}
    end
    local length=row.amplitude_m*row.facade_factor
    if not finite(length) then return {accepted=false,multipath_enu_m=null} end
    if length==0 then return {accepted=true,angle_rad=null,multipath_enu_m={0,0,0},horizontal_norm_m=0} end
    -- The lesson accepts a prepared draw; neither the lesson nor city replay
    -- represents a live observation.
    if not finite(u) or u<=0 or u>=1 then return nil end
    local theta=2*math.pi*u
    return {accepted=true,angle_rad=theta,multipath_enu_m={length*math.cos(theta),length*math.sin(theta),0},horizontal_norm_m=length}
end

-- Exact unsigned 64-bit arithmetic in four little-endian 16-bit limbs.
-- Each multiplication accumulator stays well below the IEEE-754 exact
-- integer limit, including in Lua 5.1; no platform-dependent bit library.
local B=65536
local function hex(s)
    return {tonumber(s:sub(13,16),16),tonumber(s:sub(9,12),16),
        tonumber(s:sub(5,8),16),tonumber(s:sub(1,4),16)}
end
local function xor(a,b)
    local out={}
    for i=1,4 do
        local x,y,v,bit=a[i],b[i],0,1
        for j=1,16 do
            if x%2~=y%2 then v=v+bit end
            x,y,bit=math.floor(x/2),math.floor(y/2),bit*2
        end
        out[i]=v
    end
    return out
end
local function add(a,b)
    local out,carry={},0
    for i=1,4 do
        local n=a[i]+b[i]+carry
        out[i],carry=n%B,math.floor(n/B)
    end
    return out
end
local function mul(a,b)
    local out,carry={},0
    for i=1,4 do
        local n=carry
        for j=1,i do n=n+a[j]*b[i-j+1] end
        out[i],carry=n%B,math.floor(n/B)
    end
    return out
end
local function shr(a,n)
    local out,limbs,bits={},math.floor(n/16),n%16
    local scale=2^bits
    for i=1,4 do
        local k=i+limbs
        out[i]=math.floor((a[k] or 0)/scale)+((a[k+1] or 0)%scale)*(B/scale)
    end
    return out
end
local FNV_OFFSET,FNV_PRIME=hex('cbf29ce484222325'),hex('00000100000001b3')
local INCREMENT,MIX1,MIX2=hex('9e3779b97f4a7c15'),hex('bf58476d1ce4e5b9'),hex('94d049bb133111eb')
local CITY_SEED=hex('00000000000115cd') -- decimal 71117
local function original_uniform(cell)
    local h=FNV_OFFSET
    for i=1,#cell do h=mul(xor(h,{cell:byte(i),0,0,0}),FNV_PRIME) end
    local v=add(xor(CITY_SEED,h),INCREMENT)
    v=mul(xor(v,shr(v,30)),MIX1)
    v=mul(xor(v,shr(v,27)),MIX2)
    v=shr(xor(v,shr(v,31)),12)
    local top52=((v[4]*B+v[3])*B+v[2])*B+v[1]
    return (top52+.5)/4503599627370496
end
-- Original outdoor city navigation uses floor(x/10), floor(y/10),
-- seed 71117 and .5 m amplitude, amplified 2.5x for witnessed nearby
-- metal/glass. Roof overrides and progressive spoofing are NOT modeled.
function A.city_bias(position,reflective)
    if type(position)~='table' or #position~=3 or type(reflective)~='boolean'
        or not finite(position[1]) or not finite(position[2]) or not finite(position[3]) then return nil end
    local e,n=math.floor(position[1]/10),math.floor(position[2]/10)
    if e<-2147483648 or e>2147483647 or n<-2147483648 or n>2147483647 then return nil end
    local cell=string.format('city_nav:%d:%d',e,n)
    local sample=A.evaluate({seed_hex='00000000000115cd',cell_id=cell,amplitude_m=.5,
        facade_factor=reflective and 2.5 or 1},original_uniform(cell))
    return sample and sample.accepted and sample.multipath_enu_m or nil
end
