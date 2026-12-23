-- Original Act2AdvancedProceduralGenerator (PROC-ENERGIA).
-- Unsigned 64-bit seed arithmetic is exact in double-only MTA/Lua 5.1,
-- as well as Lua 5.4. Never pass a JSON number for a large seed.
local Offers = {}
local B = 65536
local function words(hex)
    local out = {}
    for i = 0, 3 do
        out[i+1] = tonumber(hex:sub(13-i*4,16-i*4), 16)
    end
    return out
end
local c1 = words("9e3779b97f4a7c15")
local c2 = words("517cc1b727220a95")
local c3 = words("bf58476d1ce4e5b9")
local c4 = words("94d049bb133111eb")

local function multiply(a,b)
    local out,carry={},0
    for i=1,4 do
        local value=carry
        for j=1,i do value=value+a[j]*b[i+1-j] end
        out[i],carry=value%B,math.floor(value/B)
    end
    return out
end

local function add(a,b)
    local out,carry={},0
    for i=1,4 do
        local n=a[i]+b[i]+carry
        out[i],carry=n%B,math.floor(n/B)
    end
    return out,carry
end

local function parse_seed(s)
    if type(s)~='string' or #s==0 or #s>20 or not s:match('^%d+$') or
        (#s>1 and s:sub(1,1)=='0') then return nil end
    if #s==20 and s>'18446744073709551615' then return nil end
    local out,mod66={0,0,0,0},0
    for i=1,#s do
        local d=s:byte(i)-48
        out=add(multiply(out,{10,0,0,0}),{d,0,0,0})
        mod66=(10*mod66+d)%66
    end
    return out,mod66
end

local function bitxor(a,b)
    local out,bit=0,1
    for _=1,16 do
        if a%2~=b%2 then out=out+bit end
        a,b=math.floor(a/2),math.floor(b/2)
        bit=bit*2
    end
    return out
end

local function xor(a,b)
    return {bitxor(a[1],b[1]),bitxor(a[2],b[2]),bitxor(a[3],b[3]),bitxor(a[4],b[4])}
end

local function rshift(a,bits)
    local skip=math.floor(bits/16)
    local rem=bits%16
    local divisor=2^rem
    local out={}
    for i=1,4 do
        out[i]=math.floor((a[i+skip] or 0)/divisor)+((a[i+skip+1] or 0)%divisor)*(B/divisor)
    end
    return out
end

local function order_key(seed,zero_index)
    local x=xor(seed,add(multiply({zero_index,0,0,0},c1),c2))
    x=multiply(xor(x,rshift(x,30)),c3)
    x=multiply(xor(x,rshift(x,27)),c4)
    return xor(x,rshift(x,31))
end

local function key_less(a,b)
    for i=4,1,-1 do
        if a.key[i]~=b.key[i] then return a.key[i]<b.key[i] end
    end
    return a.index<b.index
end

-- Pure offer metadata: no contract activation, storage, clock or ledger writes.
function Offers.generate(seed)
    local words_,mod66=parse_seed(seed)
    if not words_ then return nil end
    local ridge=words_[1]%2==1
    local count=3+math.floor(mod66/11)
    local keys={}
    for i=1,8 do keys[i]={index=i,key=order_key(words_,i-1)} end
    table.sort(keys,key_less)
    local ids={}
    for i=1,count do ids[i]=string.format('%02d',keys[i].index) end
    table.sort(ids)
    local variant=ridge and 'energia_serra_ridge' or 'energia_serra_foothill'
    return {
        seed=seed, id='proc_energia_'..variant..'_'..seed, variant=variant,
        area_id=ridge and 'serra_ridge_feeder' or 'serra_power_corridor',
        ridge=ridge, level=ridge and 5 or 4, storage=ridge and 60 or 45,
        route_estimate_seconds=ridge and 1500 or 1200, ids=ids,
        coords=(ridge and 7000 or 4000)+120*count, xp=175+15*count,
        client_reputation=2, required_capabilities={'camera','gnss_rtk'}
    }
end

GSA.serra_utility_offers=Offers
