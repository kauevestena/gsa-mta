local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/gimbalina_recovery.lua')
local f = assert(io.open(fixture, 'rb'))
local shared = GSA.codec.decode(f:read('*a'))
f:close()
assert(shared.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local player, other, vehicle = {}, {}, {}
local command, writes = nil, {}
function addCommandHandler(name, cb)
    assert(name == 'gsagimbalina' and command == nil)
    command = cb
end
function isElement(x) return x == player or x == other or x == vehicle end
function getElementType(x) return x == vehicle and 'vehicle' or 'player' end
function outputChatBox(message, who)
    assert(who == player or who == other)
    writes[#writes + 1] = {message, who}
end
local function forbidden() error('Prepared practice touched live state') end
getPlayerAccount, getAccountData, setAccountData, givePlayerMoney = forbidden, forbidden, forbidden, forbidden
createPed, createPickup, triggerEvent, addEventHandler, setTimer = forbidden, forbidden, forbidden, forbidden, forbidden
dofile(resource .. '/server/gimbalina_practice.lua')
local count = 0
for i, name in ipairs({'ordinary', 'retreat'}) do
    local actual = GSA.gimbalinaPractice.replay(name)
    local expected = shared.cases[i].steps
    assert(#actual == #expected)
    for j, row in ipairs(actual) do
        for k, v in pairs(expected[j].expected) do assert(row[k] == v, expected[j].id .. ': ' .. k) end
        for k, v in pairs(row) do assert(expected[j].expected[k] == v, expected[j].id .. ': ' .. k) end
        count = count + 1
    end
end
assert(count == 21)
command(nil, 'gsagimbalina', 'office')
command(vehicle, 'gsagimbalina', 'corn')
assert(#writes == 0)
command(player, 'gsagimbalina', 'corn', 'pt-br')
assert(#writes == 2 and writes[1][2] == player and writes[2][2] == player)
assert(writes[2][1]:find('70 para 40', 1, true) and writes[2][1]:find('0.25 s', 1, true))
command(other, 'gsagimbalina', 'retreat')
assert(#writes == 4 and writes[4][2] == other and writes[4][1]:find('5 consecutive seconds', 1, true))
command(player, 'gsagimbalina', 'office')
assert(#writes == 6 and writes[6][1]:find('unharmed at 0 stress', 1, true)
    and writes[6][1]:find('1 recorded retreat', 1, true))
command(player, 'gsagimbalina', 'unknown')
command(other, 'gsagimbalina', 'corn', 'bad')
command(player, 'gsagimbalina', 'office', 'en', 'extra')
for i = 7, 9 do assert(writes[i][1]:find('/gsagimbalina <corn|retreat|office> [en|pt]', 1, true)) end
assert(#writes == 9)
print('GSA_MTA_GIMBALINA_PRACTICE_COMMAND_PASS 21')
