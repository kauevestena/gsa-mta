-- Prepared original core quote reference, gsa-spec #249 (3cdf33371e19522c55ea69e056a271983f33fffa).
-- No installation, ownership, ledger, mission reward or scientific grade mutation.
GSA = GSA or {}
local Q = {}
GSA.originalSensorQuotes = Q

local function integer(n,low,high)
    return type(n)=='number' and n>=low and n<=high and n==math.floor(n)
end
local function nonblank(s)
    return type(s)=='string' and s:find('%S')~=nil
end

function Q.reference(input)
    if type(input)~='table' or not nonblank(input.sensor_upgrade_id)
        or not integer(input.base_price_coords,0,2147483647)
        or not integer(input.platform_level,0,6)
        or not integer(input.global_reputation,-2147483648,2147483647)
        or not integer(input.client_reputation,-2147483648,2147483647)
        or not integer(input.minimum_platform_level,0,2147483647)
        or type(input.requires_lidar_slot)~='boolean' then return nil end
    local null=GSA.codec.null
    if input.client_id~=null and type(input.client_id)~='string' then return nil end
    -- Prepared ASCII IDs mirror the source's case-insensitive lidar substring.
    if input.sensor_upgrade_id:find('[^%w_%-%s]') then return nil end
    local lidar=input.requires_lidar_slot or input.sensor_upgrade_id:lower():find('lidar',1,true)~=nil
    local required=lidar and 4 or 0
    local rep=input.global_reputation
    if input.kind=='grade' then
        if not nonblank(input.target_grade) then return nil end
        required=math.max(required,input.minimum_platform_level)
        rep=math.max(rep,nonblank(input.client_id) and input.client_reputation or 0)
    elseif input.kind=='basic' then
        if input.target_grade~=null or input.minimum_platform_level~=0 then return nil end
    else
        return nil
    end
    local discount=math.min(math.max(0,rep)/1000,0.15)
    local whole,fraction=math.modf(input.base_price_coords*discount)
    local price=math.max(0,input.base_price_coords-whole-(fraction>=0.5 and 1 or 0))
    local eligible=input.platform_level>=required
    local reason=null
    if not eligible then
        reason=lidar and 'shop.error.lidar_requires_level_4' or 'shop.error.platform_level_insufficient'
    end
    return {eligible=eligible,required_platform_level=required,current_platform_level=input.platform_level,
        base_price_coords=input.base_price_coords,discount_fraction=discount,final_price_coords=price,
        rejection_reason_key=reason,target_grade=input.target_grade}
end
