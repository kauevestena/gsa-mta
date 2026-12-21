local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
local file = assert(io.open(fixture, 'rb'))
local shared = GSA.codec.decode(file:read('*a'))
file:close()
assert(shared.schema_version == '0.1.0' and shared.scope == 'original_prepared_golden_egg_ledger')
assert(shared.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(shared.rules.slots_per_day == 5 and shared.rules.reward_coords == 10 and shared.rules.initial_balance_coords == 100)
assert(#shared.cases == 10)

local player, vehicle, messages, command = {}, {}, {}, nil
function isElement(v) return v == player or v == vehicle end
function getElementType(v) return v == player and 'player' or 'vehicle' end
function addCommandHandler(name, fn)
    assert(name == 'gsaeggpractice' and command == nil)
    command = fn
end
function outputChatBox(line, who)
    assert(who == player and #line < 200)
    messages[#messages + 1] = line
end
local function forbidden() error('Prepared examples must not touch live state') end
getElementPosition, getPlayerAccount, createPickup, getRealTime = forbidden, forbidden, forbidden, forbidden
setAccountData, givePlayerMoney, setElementData, triggerEvent = forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/server/golden_egg_practice.lua')

local function check(results)
    assert(#results == 10)
    for index, case in ipairs(shared.cases) do
        local actual = results[index]
        assert(actual.id == case.id)
        for key, want in pairs(case.expected) do
            if want == GSA.codec.null then
                assert(actual[key] == nil, case.id .. ' ' .. key)
            elseif type(want) == 'table' then
                assert(table.concat(actual[key], ',') == table.concat(want, ','), case.id .. ' ' .. key)
            else
                assert(actual[key] == want, case.id .. ' ' .. key)
            end
        end
    end
end
local replay = GSA.goldenEggPractice.replay()
check(replay)
replay[1].active_ids[1] = 'edited outside the exercise'
replay[4].balance_coords = 999
check(GSA.goldenEggPractice.replay())
for _, chapter in ipairs({'closure','reload','nextday'}) do
    for _, locale in ipairs({'EN','pt-br'}) do
        messages = {}
        command(player, 'gsaeggpractice', chapter:upper(), locale)
        assert(#messages == 2)
        assert(messages[1]:find(locale == 'EN' and 'No eggs placed' or 'Não coloca ovos', 1, true))
        assert(messages[2]:find(chapter == 'nextday' and 'egg_day_004_slot_02' or 'egg_day_003_slot_02', 1, true))
        assert(messages[2]:find(chapter == 'closure' and '10 Coords' or '0 Coords', 1, true))
    end
end
messages = {}
command(nil, 'gsaeggpractice', 'reload')
command(vehicle, 'gsaeggpractice', 'reload')
assert(#messages == 0)
for _, args in ipairs({{}, {'unknown'}, {'reload','unknown'}, {'closure','en','extra'}}) do
    messages = {}
    command(player, 'gsaeggpractice', args[1], args[2], args[3])
    assert(#messages == 1 and messages[1]:find('/gsaeggpractice', 1, true))
end
messages = {}
command(player, 'gsaeggpractice', 'reload')
assert(messages[2]:find('After reload', 1, true))
print('GSA_MTA_ORIGINAL_GOLDEN_EGG_PRACTICE_PASS 10')
