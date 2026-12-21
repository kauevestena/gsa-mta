-- The original F18 claim rule. The reference command remains read-only.
-- An engine adapter must independently verify eligibility before calling this.
local entries = {
    card_mercator = 'geopedia_card_mercator',
    card_robinson = 'geopedia_card_robinson',
    card_gall_peters = 'geopedia_card_gall_peters',
    card_utm = 'geopedia_card_utm',
    card_lambert = 'geopedia_card_lambert',
    card_stereographic = 'geopedia_card_stereographic',
}

local function read_ids(list)
    if type(list) ~= 'table' then return nil end
    local ids, count, highest = {}, 0, 0
    for key, value in pairs(list) do
        if type(key) ~= 'number' or key < 1 or key ~= math.floor(key)
            or type(value) ~= 'string' or value == '' or ids[value] then return nil end
        ids[value] = true
        count = count + 1
        highest = math.max(highest, key)
    end
    if highest ~= count then return nil end
    return ids
end

local function ordered(ids)
    local list = {}
    for id in pairs(ids) do list[#list + 1] = id end
    table.sort(list)
    return list
end

local function pickup(state, card, blocked)
    local entry = entries[card]
    if not entry or type(state) ~= 'table' or type(blocked) ~= 'boolean' then
        return nil, 'invalid_projection_card_pickup'
    end
    local claims, unlocked = read_ids(state.claimed_ids), read_ids(state.unlocked_ids)
    if not claims or not unlocked then return nil, 'invalid_projection_card_state' end
    for id in pairs(claims) do
        if not entries[id] then return nil, 'invalid_projection_card_state' end
    end
    local duplicate, reason, new_entry = false, nil, nil
    if blocked then
        reason = 'collectible.area_temporarily_blocked'
    else
        duplicate = claims[card] == true
        claims[card] = true
        unlocked[entry] = true
        if duplicate then
            reason = 'collectible.already_claimed'
        else
            new_entry = entry
        end
    end
    -- No mutation of the caller's save; adapter owns persistence.
    return {claimed_ids = ordered(claims), unlocked_ids = ordered(unlocked),
        accepted = not blocked, duplicate = duplicate, reward_coords = 0, reason = reason, new_entry = new_entry}
end

GSA.projectionCardClaims = {pickup = pickup, entry = function(card) return entries[card] end}
