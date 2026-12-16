local resource = assert(arg[1])
dofile(resource .. '/core/finale_sector_review.lua')
local chat, handler = {}, nil
local a, b, vehicle = {kind='player'}, {kind='player'}, {kind='vehicle'}
function addCommandHandler(name, callback)
    assert(name == 'gsafinalepractice' and not handler)
    handler = callback
end
function isElement(p) return p == a or p == b or p == vehicle end
function getElementType(p) return p.kind end
function outputChatBox(message, player)
    assert((player == a or player == b) and #message < 256)
    chat[#chat+1] = {message=message, player=player}
end
function getPlayerAccount() error('private drill must not read campaign progress') end
function setAccountData() error('private drill must not write campaign progress') end
dofile(resource .. '/server/finale_practice.lua')
local function run(player, count, ...)
    local n = #chat
    handler(player, 'gsafinalepractice', ...)
    assert(#chat == n+count)
    local messages = {}
    for i = n+1, #chat do
        assert(chat[i].player == player)
        messages[#messages+1] = chat[i].message
    end
    return table.concat(messages, '\n')
end
local function must(text, phrase) assert(text:find(phrase, 1, true), text) end
run(false, 0, 'after')
run(vehicle, 0, 'before')
must(run(a, 2), 'Arnaldo')
must(run(b, 1, 'start'), '[before|after|profile]')
must(run(a, 1, 'after', 'extra'), '[before|after|profile]')
local before = run(a, 2, 'before')
local after = run(b, 2, 'after')
local profile = run(b, 2, 'profile')
must(before, 'Protected batches: 4 | sectors uploaded: 3/4 | sectors passing both reviews: 3/4.')
must(before, 'Serra: no protected upload')
must(after, 'Protected batches: 4 | sectors uploaded: 4/4 | sectors passing both reviews: 4/4.')
must(after, 'No payout or campaign completion')
must(profile, 'Protected batches: 4 | sectors uploaded: 4/4 | sectors passing both reviews: 3/4.')
must(profile, 'Serra: point cloud passed, pavement profile did not')
assert(run(a, 2, 'after') == after and run(b, 2, 'before') == before)
print('GSA_MTA_FINALE_PRACTICE_PRIVATE_PASS four uploads do not guarantee four passing sectors')
