GSA = {}
dofile('resources/gsa/core/codec.lua')
local f = assert(io.open('tests/fixtures/proc-inventory-clocks.json','rb'))
local suite = GSA.codec.decode(f:read('*a')); f:close()
assert(suite.suite == 'proc-inventory-clocks/0.1.0' and suite.units == 'game_seconds')
assert(suite.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and #suite.variants == 4)
local calls, player, vehicle, handler = {}, {}, {}, nil
function isElement(x) return x == player or x == vehicle end
function getElementType(x) return x == player and 'player' or 'vehicle' end
function addCommandHandler(name, cb) assert(name == 'gsaofferclock' and not handler); handler = cb end
function outputChatBox(line, only, _, _, _, color)
    assert(only == player and color == false and #line < 190)
    calls[#calls+1] = line
end
local function no() error('reference command touched live state') end
getTime, getTickCount, getPlayerAccount, getAccountData = no, no, no, no
setAccountData, setTime, givePlayerMoney, triggerClientEvent = no, no, no, no
dofile('resources/gsa/server/inventory_offer_clock_reference.lua')
local keys = {drainage_west='drain-west',drainage_east='drain-east',sidewalks_loop_a='sidewalk-a',sidewalks_loop_b='sidewalk-b'}
local lang = {
    en = {heading='not an active deadline', board='[GSA] City board: due %s; expires %s.',
        raw='[GSA] Standalone generator: due %s; expires %s.'},
    pt = {heading='não é prazo ativo', board='[GSA] Quadro da cidade: entrega às %s; expira às %s.',
        raw='[GSA] Gerador isolado: entrega às %s; expira às %s.'},
}
local function label(a)
    return a[2] .. (a[1] == 0 and '' or (' (+%d d)'):format(a[1]))
end
local unique, witnessed = {}, 0
for _,variant in ipairs(suite.variants) do
    local route = assert(keys[variant.id])
    assert(not unique[route]); unique[route] = true
    assert(#variant.cases == 3)
    for _,case in ipairs(variant.cases) do
        local time = ('%02d:%02d'):format(math.floor(case.accepted / 3600), (case.accepted % 3600) / 60)
        for locale, msg in pairs(lang) do
            calls = {}
            handler(player, 'gsaofferclock', locale, route, time)
            assert(#calls == 3 and calls[1]:find(msg.heading, 1, true), route)
            local expected = case.path == 'city_board' and msg.board or msg.raw
            assert(calls[case.path == 'city_board' and 2 or 3] ==
                expected:format(label(case.due_day_time), label(case.expiry_day_time)), route)
            witnessed = witnessed + 1
        end
    end
end
assert(witnessed == 24)
for _, invalid in ipairs({'00:60','24:00','2:30','-1:00','22:00:00','not a time'}) do
    calls = {}
    handler(player, 'gsaofferclock', 'sidewalk-b', invalid)
    assert(#calls == 1 and calls[1]:find('HH:MM',1,true))
end
for _, args in ipairs({{'__index','22:00'},{'sidewalk-b','22:00','extra'}, {}}) do
    calls = {}
    handler(player, 'gsaofferclock', (table.unpack or unpack)(args))
    assert(#calls == 1 and calls[1]:find('Routes:',1,true))
end
calls = {}
handler(vehicle,'gsaofferclock','sidewalk-b','22:00')
handler(nil,'gsaofferclock','sidewalk-b','22:00')
assert(#calls == 0)
print('GSA_MTA_ORIGINAL_INVENTORY_OFFER_CLOCK_PASS 12 2')
