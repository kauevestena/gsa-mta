local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/port_works_transfer.lua')
local J, T = GSA.codec, GSA.port_works_transfer

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local data = assert(file:read('*a'))
    assert(file:close())
    return J.decode(data)
end

local suite = read(inputs)
assert(suite.suite == 'hist-10-field-transfer/0.1.0' and #suite.cases == 13)
local original = J.encode(suite)
local actual = {}
for _, case in ipairs(suite.cases) do
    assert(not actual[case.id])
    local active, observed = nil, {}
    for _, update in ipairs(case.actions) do
        local sample = {}
        for key, value in pairs(suite.defaults) do sample[key] = value end
        for key, value in pairs(update) do sample[key] = value end
        -- A null overrides the default pad: the player has left both pads.
        if sample.pad == J.null then sample.pad = nil end
        local prev = J.encode(active)
        local event, request
        local prior = active
        active, event, request = T.advance(active, sample)
        assert(J.encode(prior) == prev, 'countdown mutated caller state')
        if request ~= nil then event = event .. ':' .. tostring(request) end
        observed[#observed + 1] = event
    end
    actual[case.id] = observed
end
assert(J.encode(suite) == original, 'fixture was mutated')
local truth = read(expected)
assert(truth.suite == suite.suite and J.encode(actual) == J.encode(truth.events),
    J.encode(actual))
local sample = {op = 'tick', pad = 0, speed_mps = 0, pending = 1, mms_mode = true,
    dt_s = math.huge, active_snapshot = true, now_s = 1, expires_s = 10}
local state, event, request = T.advance({pad = 0, remaining_s = 2}, sample)
assert(state == nil and event == 'invalid_observation' and request == nil)
sample.dt_s = -1
state, event, request = T.advance({pad = 0, remaining_s = 2}, sample)
assert(state == nil and event == 'invalid_observation' and request == nil)
print('GSA_MTA_PORT_WORKS_TRANSFER_PASS original countdown and commit-request gates')
