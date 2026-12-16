-- MTA API doubles for private chat and shared fixture preservation.
local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/rain_recipe.lua')
local R, J = GSA.rain_recipe, GSA.codec
local f = assert(io.open(fixture, 'rb'))
local suite = J.decode(assert(f:read('*a')))
assert(f:close())
local original = suite.protected_uploads.corridor
local review, review_calls = R.review, 0
R.review = function(points, recipe, clip)
    assert(#points == 7 and J.encode(clip) == J.encode(suite.synthetic_clip))
    for i, point in ipairs(points) do
        local expected = original[i]
        assert(point.id == expected.id and point.intensity == expected.intensity
            and J.encode(point.position_enu_m) == J.encode(expected.position_enu_m))
    end
    local before = J.encode(points)
    local result, outside = review(points, recipe, clip)
    assert(J.encode(points) == before)
    review_calls = review_calls + 1
    return result, outside
end

local guest, other, nonplayer = {kind='player'}, {kind='player'}, {kind='car'}
local chat, command = {}, nil
function addCommandHandler(name, handler)
    assert(name == 'gsarainpractice' and not command)
    command = handler
end
function isElement(value) return value == guest or value == other or value == nonplayer end
function getElementType(value) return value.kind end
function outputChatBox(message, player)
    assert(player == guest or player == other)
    assert(#message <= 256, 'MTA chat string too long')
    chat[#chat+1] = {message=message, player=player}
end
function getPlayerAccount() error('practice must not read an account') end
function setAccountData() error('practice must not update an account') end
function getTime() error('practice must not read the game clock') end
function setWeather() error('practice must not change weather') end
dofile(resource .. '/server/rain_practice.lua')
assert(command)
local function run(player, count, ...)
    local before = #chat
    command(player, 'gsarainpractice', ...)
    assert(#chat == before+count)
    local lines = {}
    for i=before+1,#chat do
        assert(chat[i].player == player)
        lines[#lines+1] = chat[i].message
    end
    return table.concat(lines, '\n')
end
local function contains(s, pattern) assert(s:find(pattern, 1, true), s) end
run(false, 0, 'on')
run(nonplayer, 0, 'off')
local intro = run(guest, 4)
contains(intro, 'even dim or outside the road')
contains(intro, 'Predict whether A and G survive')
contains(intro, 'No campaign progress')
contains(run(other, 1, 'dry'), '[off|on]')
contains(run(guest, 1, 'on', 'extra'), '[off|on]')
assert(review_calls == 0)
local on = run(guest, 2, 'on')
contains(on, 'raw: 7 | removed by recipe: 3 | outside road after recipe: 0.')
contains(on, 'Road point IDs: A, D, E, F.')
local off = run(other, 2, 'off')
contains(off, 'raw: 7 | removed by recipe: 0 | outside road after recipe: 2.')
contains(off, 'Road point IDs: A, D, E, F, G.')
assert(run(guest, 2, 'off') == off)
assert(run(other, 2, 'on') == on and review_calls == 4)
print('GSA_MTA_RAIN_PRACTICE_PASS private off/on review of the same immutable upload')
