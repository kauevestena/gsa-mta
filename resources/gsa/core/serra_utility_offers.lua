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

-- Original PROC-OBRAS generator witness and the separate city handoff.
-- Reuse exact unsigned-seed hashing, not the historical Port works contract.
function Offers.generate_earthworks(seed)
    local words_=parse_seed(seed)
    if not words_ then return nil end
    local mod44=0
    for i=1,#seed do mod44=(10*mod44+seed:byte(i)-48)%44 end
    local count=3+math.floor(mod44/11)
    local retaining=words_[1]%2==1
    local ids={
        'serra_slope_cut_01','serra_slope_cut_02','serra_slope_cut_03','serra_slope_cut_04',
        'serra_ground_plane_01','serra_ground_plane_02'
    }
    local keys={}
    for i=1,#ids do keys[i]={index=i,key=order_key(words_,i-1)} end
    table.sort(keys,key_less)
    local selected={}
    for i=1,count do selected[i]=ids[keys[i].index] end
    table.sort(selected)
    local variant=retaining and 'obras_retaining_wall' or 'obras_slope_earthworks'
    return {seed=seed,id='proc_obras_'..variant..'_'..seed,variant=variant,
        title={['en-US']='Serra earthworks point cloud',['pt-BR']='Nuvem de terraplenagem na Serra'},
        client_id='construction_corp',product='point_cloud',
        generator_area=retaining and 'serra_retaining_corridor' or 'serra_earthworks_cut',
        generator_feature_ids=selected,city_area='serra_earthworks_cut',city_feature_ids={},
        minimum_platform_level=5,storage_units=retaining and 150 or 120,
        route_estimate_seconds=retaining and 2100 or 1800,
        base_coords=7000+120*count,base_xp=175+15*count,client_reputation=2,
        required_capabilities={'lidar','imu','dmi'}}
end

local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end

-- Prepared boundary examples only; no real pad, transfer or Office action.
function Offers.earthworks_upload(distance,speed,correct_sector,platform_level)
    return finite(distance) and distance>=0 and distance<=5 and finite(speed)
        and math.abs(speed)<=.5 and correct_sector==true and finite(platform_level)
        and platform_level%1==0 and platform_level>=5 and platform_level<=6
end

function Offers.earthworks_office(pending,slices,points,cloud_pass)
    return pending==0 and finite(slices) and slices%1==0 and slices>0
        and finite(points) and points%1==0 and points>0 and cloud_pass==true
end

function Offers.earthworks_upload_examples()
    return {
        {id='inclusive_limits',distance=5,speed=.5,sector=true,level=5},
        {id='outside_pad',distance=5.01,speed=.5,sector=true,level=5},
        {id='moving_in_reverse',distance=5,speed=-.51,sector=true,level=5},
        {id='other_sector',distance=5,speed=.5,sector=false,level=5},
        {id='kombi',distance=5,speed=.5,sector=true,level=4},
        {id='van',distance=5,speed=.5,sector=true,level=6}
    }
end

function Offers.earthworks_office_examples()
    return {
        {id='qualified_prepared_cloud',pending=0,slices=1,points=12,cloud=true},
        {id='still_pending',pending=1,slices=1,points=12,cloud=true},
        {id='wrong_sector_or_unqualified_slices',pending=0,slices=0,points=0,cloud=true},
        {id='all_points_rejected',pending=0,slices=1,points=0,cloud=true},
        {id='prepared_cloud_fails',pending=0,slices=1,points=12,cloud=false}
    }
end

-- Original optional PROC-TUNEL. Both generator witnesses are preserved;
-- only the Port area has the original city's LiDAR collection route.
function Offers.generate_tunnel(seed)
    local words_=parse_seed(seed)
    if not words_ then return nil end
    local mod44=0
    for i=1,#seed do mod44=(10*mod44+seed:byte(i)-48)%44 end
    local count=3+math.floor(mod44/11)
    local serra=words_[1]%2==1
    local keys={}
    for i=1,6 do keys[i]={index=i,key=order_key(words_,i-1)} end
    table.sort(keys,key_less)
    local selected={}
    for i=1,count do selected[i]=string.format('tunnel_lining_rib_%02d',keys[i].index) end
    table.sort(selected)
    local variant=serra and 'tunel_serra_gallery' or 'tunel_port_mouth_200m'
    local area=serra and 'serra_tunnel_section' or 'port_tunnel_section'
    return {seed=seed,id='proc_tunel_'..variant..'_'..seed,variant=variant,
        title={['en-US']='Port tunnel section scan',['pt-BR']='Varredura de seção do túnel'},
        client_id='university',region_id='port',product='point_cloud',required_capabilities={'lidar','imu','dmi'},
        city_requirements_reference='PortTunnelQuality.Requirements',
        generator_area=area,generator_feature_ids=selected,city_area=area,city_feature_ids={},
        minimum_platform_level=4,storage_units=serra and 110 or 90,
        route_estimate_seconds=serra and 1700 or 1400,
        base_coords=4000+120*count,base_xp=175+15*count,client_reputation=2,
        calm=true,city_due_seconds=28800,city_expiry_seconds=43200,city_lidar_route_supported=not serra}
end

-- These availability arguments are prepared examples, not the port's live
-- career state. The Serra witness is listed but acceptance is disabled.
function Offers.tunnel_board_reference(seed,port_unlocked,platform_available)
    local offer=Offers.generate_tunnel(seed)
    if not offer or type(port_unlocked)~='boolean' or type(platform_available)~='boolean' then return nil end
    local listed=port_unlocked and platform_available
    return {offer=offer,listed=listed,accept_enabled=listed and offer.city_lidar_route_supported}
end
