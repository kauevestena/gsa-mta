local resource = assert(arg[1])
dofile(resource .. '/core/serra_boundary_pair.lua')
local chat, handler = {}, nil
local a, b, car = {kind='player'}, {kind='player'}, {kind='car'}
function addCommandHandler(name, callback)
    assert(name == 'gsaserrapractice' and not handler)
    handler = callback
end
function isElement(p) return p == a or p == b or p == car end
function getElementType(p) return p.kind end
function outputChatBox(message, player)
    assert((player == a or player == b) and #message < 256)
    chat[#chat+1] = {message=message, player=player}
end
function getPlayerAccount() error('private drill must not read a campaign') end
function setAccountData() error('private drill must not write a campaign') end
dofile(resource .. '/server/serra_practice.lua')
local function run(player, count, ...)
    local n = #chat
    handler(player, 'gsaserrapractice', ...)
    assert(#chat == n+count)
    local messages = {}
    for i = n+1, #chat do
        assert(chat[i].player == player)
        messages[#messages+1] = chat[i].message
    end
    return table.concat(messages, '\n')
end
local function must(text, phrase) assert(text:find(phrase, 1, true), text) end
run(false, 0, 'agree')
run(car, 0, 'recheck')
local intro = run(a, 3)
must(intro, 'Mestre Bastos')
must(intro, 'without moving the published mark')
must(intro, 'does not affect the campaign')
must(run(b, 1, 'x'), '[agree|recheck|shot]')
must(run(a, 1, 'agree', 'extra'), '[agree|recheck|shot]')
local agree = run(a, 2, 'agree')
local recheck = run(b, 2, 'recheck')
must(agree, 'difference: 0.04 m | horizontal offset: 2.00 m')
must(agree, 'confirms horizontal displacement')
must(recheck, 'difference: 0.10 m | horizontal offset: 2.00 m')
must(recheck, 'not enough to confirm movement')
assert(run(b, 2, 'agree') == agree and run(a, 2, 'recheck') == recheck)
local shot = run(a, 2, 'shot')
must(shot, 'azimuth zero points east, not north')
must(shot, '1.45 m above station ground')
must(shot, 'Reduced ENU: (106.00, 200.00, 51.45) m')
must(shot, 'not a station pair or proof of movement')
assert(run(b, 2, 'shot') == shot)
print('GSA_MTA_SERRA_STATION_PRACTICE_PASS')
print('GSA_MTA_SERRA_PRACTICE_PRIVATE_PASS same offset; only one pair confirms; no campaign access')
