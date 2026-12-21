local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
local f = assert(io.open(fixture, 'rb'))
local spec = GSA.codec.decode(f:read('*a'))
f:close()
assert(spec.schema_version == '0.1.0' and spec.scope == 'original_prepared_gimbalina_recovery')
assert(spec.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local function forbidden() error('Recovery must not access account, world, inventory or chat') end
getPlayerAccount, getAccountData, setAccountData, givePlayerMoney = forbidden, forbidden, forbidden, forbidden
createPed, createPickup, triggerEvent, outputChatBox = forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/core/gimbalina_recovery.lua')
local kernel = GSA.gimbalinaRecovery
local count = 0
for _, c in ipairs(spec.cases) do
    local current = assert(kernel.restore(c.initial))
    for _, step in ipairs(c.steps) do
        local prior = assert(kernel.restore(current))
        local next_state, problem, fed
        if step.op == 'restore' then
            next_state, problem = kernel.restore(GSA.codec.decode(GSA.codec.encode(current)))
        else
            next_state, problem, fed = kernel.apply(current, step)
        end
        assert(next_state and next_state ~= current and not problem, c.id .. '/' .. step.id)
        assert(fed == step.expected.fed, step.id .. ': corn outcome')
        for k, value in pairs(next_state) do
            assert(step.expected[k] == value, step.id .. ': ' .. k)
        end
        for k, value in pairs(step.expected) do
            if k ~= 'fed' then assert(next_state[k] == value, step.id .. ': ' .. k) end
        end
        for k, value in pairs(prior) do assert(current[k] == value, step.id .. ': input mutated') end
        assert(not next_state.injured)
        current, count = next_state, count + 1
    end
end
assert(count == 21)
local base = spec.cases[1].initial
for _, event in ipairs({
    {}, {op = 'startle', kind = 'unknown'}, {op = 'tick', elapsed_s = 0, resting = false},
    {op = 'tick', elapsed_s = math.huge, resting = false}, {op = 'tick', elapsed_s = 1}
}) do
    local result, problem = kernel.apply(base, event)
    assert(not result and problem == 'invalid_gimbalina_event')
end
local invalid = assert(kernel.restore(base))
invalid.fled, invalid.retreat_count = true, 0
assert(not kernel.restore(invalid))
invalid = assert(kernel.restore(base))
invalid.injured = true
assert(not kernel.restore(invalid))
print('GSA_MTA_ORIGINAL_GIMBALINA_RECOVERY_PASS 21')
