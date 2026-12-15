-- MTA API doubles: no account or campaign APIs should be used by standalone practice.
local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/viaduct_height_form.lua')

local commands, chat = {}, {}
local guest, another, nonplayer = {kind = 'player'}, {kind = 'player'}, {kind = 'vehicle'}
function addCommandHandler(name, handler) commands[name] = handler end
function isElement(value) return value == guest or value == another or value == nonplayer end
function getElementType(value) return value.kind end
function outputChatBox(message, player)
    assert(player == guest or player == another, 'practice output must have a private player recipient')
    chat[#chat + 1] = {message = message, player = player}
end
function getPlayerAccount() error('standalone practice must not access accounts') end
function setAccountData() error('standalone practice must not write account data') end

dofile(resource .. '/server/height_practice.lua')
local practice = assert(commands.gsaheightpractice)
practice(false, 'gsaheightpractice')
practice(nonplayer, 'gsaheightpractice', 'V01', '100.8', '89.5765')
assert(#chat == 0)

practice(guest, 'gsaheightpractice')
assert(#chat == 3 and chat[1].message:find('Standalone practice only', 1, true)
    and chat[1].message:find('H = h - N_g', 1, true))
for i = 1, 3 do assert(chat[i].player == guest) end

local file = assert(io.open(fixture, 'rb'))
local suite = GSA.codec.decode(assert(file:read('*a')))
assert(file:close())
for _, control in ipairs(suite.published_controls) do
    local cue = string.format('%s: h %.1f m, N_g %.4f m', control.id, control.h_m, control.n_g_m)
    assert(chat[2].message:find(cue, 1, true))
end

local function try(player, phrase, ...)
    local before = #chat
    practice(player, 'gsaheightpractice', ...)
    assert(#chat == before + 1 and chat[#chat].player == player)
    assert(chat[#chat].message:find(phrase, 1, true), chat[#chat].message)
end
try(another, 'Both fields are within 0.02 m', 'v01', '100.82', '89.5565')
try(guest, 'The two fields look swapped', 'V02', '89.7185', '101.0')
try(guest, 'Try again', 'V03', '101.2', '12')
local wrong = chat[#chat].message
try(guest, 'Try again', 'V03', '101.2', '89.8815')
assert(chat[#chat].message == wrong, 'feedback must not disclose numeric error')
try(guest, 'Use /gsaheightpractice', 'V04', '101.0', '89.7')
try(guest, 'Use /gsaheightpractice', 'V01', '100,8', '89.5765')
try(guest, 'Use /gsaheightpractice', 'V01', '100.8', 'nan')
try(guest, 'Use /gsaheightpractice', 'V01', '100.8')
try(guest, 'Use /gsaheightpractice', 'V01', '100.8', '89.5765', 'extra')
for _, control in ipairs(suite.published_controls) do
    local expected = string.format('%.4f', control.h_m - control.n_g_m)
    for _, entry in ipairs(chat) do
        assert(not entry.message:find(expected, 1, true), 'answer leaked into practice output')
    end
end
print('PASS private standalone height practice: published cues, distinct feedback, no answer or account access')
