local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
local f = assert(io.open(fixture, 'rb'))
local spec = GSA.codec.decode(f:read('*a'))
f:close()
assert(spec.schema_version == '0.1.0' and spec.scope == 'original_prepared_projection_card_unlock')
assert(spec.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #spec.cases == 10)
local function forbidden() error('The claim kernel must not access client, server account, or ledger') end
getPlayerAccount, getAccountData, setAccountData, outputChatBox = forbidden, forbidden, forbidden, forbidden
addCommandHandler, createPickup, givePlayerMoney, triggerEvent = forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/core/projection_card_claims.lua')
local claims = GSA.projectionCardClaims
local mapping_count = 0
for card, entry in pairs(spec.card_entries) do
    assert(claims.entry(card) == entry)
    mapping_count = mapping_count + 1
end
assert(mapping_count == 6)

local current = spec.initial
for _, c in ipairs(spec.cases) do
    local before = table.concat(current.claimed_ids, ',') .. '|' .. table.concat(current.unlocked_ids, ',')
    local result
    if c.op == 'pickup' then
        result = assert(claims.pickup(current, c.card_id, c.temporarily_blocked))
        assert(table.concat(current.claimed_ids, ',') .. '|' .. table.concat(current.unlocked_ids, ',') == before,
            'Kernel must not mutate caller data')
    elseif c.op == 'restore' then
        result = {claimed_ids = c.claimed_ids, unlocked_ids = c.unlocked_ids}
    else
        assert(c.op == 'browse' and claims.entry(c.card_id) == spec.card_entries[c.card_id])
        result = {claimed_ids = current.claimed_ids, unlocked_ids = current.unlocked_ids}
    end
    for k, want in pairs(c.expected) do
        if want == GSA.codec.null then
            assert(result[k] == nil, c.id .. ' ' .. k)
        elseif type(want) == 'table' then
            assert(table.concat(result[k], ',') == table.concat(want, ','), c.id .. ' ' .. k)
        else
            assert(result[k] == want, c.id .. ' ' .. k)
        end
    end
    current = result
end

assert(claims.entry('unknown') == nil)
local state, error_key = claims.pickup(current, 'unknown', false)
assert(state == nil and error_key == 'invalid_projection_card_pickup')
state, error_key = claims.pickup(current, 'card_mercator', nil)
assert(state == nil and error_key == 'invalid_projection_card_pickup')
for _, invalid in ipairs({
    {claimed_ids = {'unknown'}, unlocked_ids = {}},
    {claimed_ids = {'card_mercator','card_mercator'}, unlocked_ids = {}},
    {claimed_ids = {[3] = 'card_mercator'}, unlocked_ids = {}},
    {claimed_ids = {}, unlocked_ids = {false}},
}) do
    state, error_key = claims.pickup(invalid, 'card_mercator', false)
    assert(state == nil and error_key == 'invalid_projection_card_state')
end
print('GSA_MTA_ORIGINAL_PROJECTION_CARD_CLAIMS_PASS 10')
