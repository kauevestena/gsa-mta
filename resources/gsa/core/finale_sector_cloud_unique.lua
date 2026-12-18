-- Original Office evaluator identity on prepared measurements only.
-- Uses exact decimal strings for signed 64-bit IDs; false represents null
-- in the ordered submitted list so raw counts include empty entries.
GSA = GSA or {}
local F = {}
GSA.finale_sector_cloud_unique = F
local signed_limit = 9223372036854775808.0

local function canonical_id(id)
    if type(id) ~= 'string' then return false end
    if id == '0' then return true end
    local negative = id:sub(1,1) == '-'
    local digits = negative and id:sub(2) or id
    if not digits:match('^[1-9][0-9]*$') then return false end
    local max_id = negative and '9223372036854775808' or '9223372036854775807'
    return #digits < #max_id or (#digits == #max_id and digits <= max_id)
end

local function round_even(value, factor)
    assert(type(value) == 'number', 'expected numeric prepared observation')
    local scaled = value*factor
    assert(scaled >= -signed_limit and scaled < signed_limit, 'prepared key outside signed 64-bit range')
    local lower = math.floor(scaled)
    local fraction = scaled-lower
    if fraction > .5 or (fraction == .5 and lower%2 ~= 0) then lower = lower+1 end
    return lower == 0 and 0 or lower
end

local function spatial_key(row)
    local p, ret = row.position_enu_m, row.return_number
    assert(type(ret) == 'number' and ret >= -2147483648 and ret <= 2147483647
        and ret == math.floor(ret), 'invalid prepared return number')
    -- Avoid concatenating Lua's default short number strings: rounded keys
    -- can reach nanosecond epochs larger than the exact increment range.
    return string.format('%.0f|%.0f|%.0f|%.0f|%d',
        round_even(row.physical_timestamp_seconds,1e9),
        round_even(p[1],1e5), round_even(p[2],1e5), round_even(p[3],1e5),ret)
end

-- The earliest submitted ID claims its identity even when its spatial
-- key is already taken. Keep that order across server work slices.
function F.selector()
    local seen_ids, seen_keys = {}, {}
    return function(row)
        if row == false then return false end
        assert(type(row) == 'table' and canonical_id(row.sample_id), 'expected canonical signed 64-bit sample ID')
        if seen_ids[row.sample_id] then return false end
        seen_ids[row.sample_id] = true
        local key = spatial_key(row)
        if seen_keys[key] then return false end
        seen_keys[key] = true
        return true
    end
end

function F.select(submitted)
    local admit,kept=F.selector(),{}
    for _,row in ipairs(submitted) do
        if admit(row) then kept[#kept+1]=row end
    end
    return {raw_count=#submitted,unique_count=#kept,kept=kept}
end
