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
must(run(b, 1, 'x'), '[agree|recheck|shot|layout <1–6>|office|inventory]')
must(run(a, 1, 'agree', 'extra'), '[agree|recheck|shot|layout <1–6>|office|inventory]')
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
local layout = run(a, 3, 'layout', '1')
must(layout, 'Historical prism ENU (501345, 7401655, 128.700)')
must(layout, 'A ground (501341, 7401647, 127.664) m; B ground (501349, 7401647, 127.888)')
must(layout, 'Instrument elevations: 129.114 / 129.338 m')
must(layout, 'Pads are not observing stations')
must(run(b, 3, 'layout', '6'), 'Historical prism ENU (501770, 7401620, 139.620)')
must(run(b, 1, 'layout', '7'), 'from 1 to 6')
assert(run(a, 3, 'layout') == layout)
local office = run(a, 3, 'office')
must(office, 'Published prism stays (501345, 7401655, 128.700)')
must(office, '3D repeat 0.04 m | horizontal offset 2.00 m')
must(office, 'Horizontal displacement confirmed in this exercise')
assert(run(b, 3, 'office', 'confirm') == office)
local uncertain = run(b, 3, 'office', 'reobserve')
must(uncertain, '3D repeat 0.10 m | horizontal offset 2.00 m')
must(uncertain, 'does not confirm movement')
must(run(a, 3, 'office', 'below'), 'below the 1.50 m detection limit')
must(run(b, 2, 'office', 'single'), 'station B is missing')
must(run(a, 1, 'office', 'other'), '[confirm|reobserve|below|single]')
print('GSA_MTA_SERRA_RAW_OFFICE_PRACTICE_PASS')
print('GSA_MTA_SERRA_ORIGINAL_LAYOUT_PRACTICE_PASS')
print('GSA_MTA_SERRA_STATION_PRACTICE_PASS')
print('GSA_MTA_SERRA_PRACTICE_PRIVATE_PASS same offset; only one pair confirms; no campaign access')
