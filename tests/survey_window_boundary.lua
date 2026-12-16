-- MTA server API doubles. The command may read the native clock but must never set it.
local resource = assert(arg[1])
local a, b, vehicle = {}, {}, {}
local read_clock, messages, handlers = 0, {}, {}
local hour, minute
function addCommandHandler(name, handler) handlers[name] = handler end
function isElement(element) return element == a or element == b or element == vehicle end
function getElementType(element) return element == vehicle and 'vehicle' or 'player' end
function getTime() read_clock = read_clock + 1; return hour, minute end
function outputChatBox(message, player)
    assert(player == a or player == b, 'clock result must have a private player recipient')
    messages[#messages + 1] = {text = message, player = player}
end
function setTime() error('information command must not change the game clock') end
function getPlayerAccount() error('information command must not access accounts') end
function setAccountData() error('information command must not write account data') end

dofile(resource .. '/core/bus_lane.lua')
dofile(resource .. '/server/survey_window.lua')
local handle = assert(handlers.gsasurveywindow)
handle(false)
handle(vehicle)
assert(#messages == 0 and read_clock == 0)

local function check(player, h, m, expected)
    hour, minute = h, m
    local before, reads = #messages, read_clock
    handle(player, 'gsasurveywindow', '10:00')
    assert(#messages == before + 1 and messages[#messages].player == player)
    assert(read_clock == reads + (getTime and 1 or 0))
    local text = messages[#messages].text
    assert(#text <= 256 and text:find(expected, 1, true), text)
    assert(text:find('Original Bus Corridor capture window: 10:00 to before 16:00.', 1, true)
        and text:find('Informational only; the Bus Corridor mission is not playable here.', 1, true))
end
check(a, 9, 59, '09:59 is outside')
check(a, 10, 0, '10:00 is inside')
check(b, 15, 59, '15:59 is inside')
check(b, 16, 0, '16:00 is outside')
check(a, 0, 0, '00:00 is outside')
check(b, nil, nil, 'game time is unavailable')
check(a, 10, nil, 'game time is unavailable')
check(a, '10', 0, 'game time is unavailable')
check(b, 10, 60, 'game time is unavailable')
check(a, 10.5, 0, 'game time is unavailable')
check(a, 10, 0 / 0, 'game time is unavailable')
check(a, 24, 0, 'game time is unavailable')
check(a, 10, 15, '10:15 is inside')
getTime = nil
check(b, 10, 15, 'game time is unavailable')
print('PASS Bus Corridor clock witness: live server reads, exact window boundaries, midnight, unavailable and private no-write status')
