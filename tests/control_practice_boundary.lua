-- Exercise the registered server command with MTA API doubles and pinned fixture values.
local resource, fixture = assert(arg[1]), assert(arg[2])
dofile(resource .. '/core/codec.lua')
local file = assert(io.open(fixture, 'rb'))
local example = GSA.codec.decode(assert(file:read('*a')))
assert(file:close())

local commands, handlers, chat = {}, {}, {}
local a, b, vehicle = {kind = 'player'}, {kind = 'player'}, {kind = 'vehicle'}
root = {}
function addCommandHandler(name, callback) commands[name] = callback end
function addEventHandler(name, element, callback)
    assert(element == root)
    handlers[name] = callback
end
function isElement(value) return value == a or value == b or value == vehicle end
function getElementType(value) return value.kind end
function outputChatBox(message, player)
    assert(player == a or player == b, 'practice output must be private')
    chat[#chat + 1] = {message = message, player = player}
end
function getPlayerAccount() error('standalone practice must not access accounts') end
function setAccountData() error('standalone practice must not write account data') end

dofile(resource .. '/server/control_practice.lua')
local practice = assert(commands.gsacontrolpractice)
practice(false, 'gsacontrolpractice', 'fit')
practice(vehicle, 'gsacontrolpractice', 'reveal')
assert(#chat == 0)

local function try(player, count, ...)
    local before, messages = #chat, {}
    practice(player, 'gsacontrolpractice', ...)
    assert(#chat == before + count)
    for i = before + 1, #chat do
        assert(chat[i].player == player)
        messages[#messages + 1] = chat[i].message
    end
    return table.concat(messages, '\n')
end
local function includes(message, text) assert(message:find(text, 1, true), message) end
local function excludes_check(message)
    for _, variant in ipairs(example.withheld_variants) do
        assert(not message:find(variant.synthetic_reference, 1, true), 'check reference leaked before reveal')
    end
    assert(not message:find(example.synthetic_check_reading, 1, true), 'check reading leaked before reveal')
    assert(not message:find(example.expected_check_prediction, 1, true), 'check prediction leaked before reveal')
end

local intro = try(a, 2)
includes(intro, 'Optional synthetic exercise')
includes(intro, 'Inspector Bia: Keep the checkpoint out of your fit so it can test the result.')
assert(#chat[1].message <= 256 and not chat[2].message:find('Inspector Bia', 1, true))
for _, control in ipairs(example.controls) do
    includes(intro, control.published_reference .. ' / ' .. control.synthetic_reading)
end
excludes_check(intro)
local malformed = try(a, 1, 'fit', '500120.00')
includes(malformed, '[fit|reveal]')
excludes_check(malformed)
local cold = try(a, 1, 'reveal')
includes(cold, 'Fit the two controls first')
excludes_check(cold)
local fitted = try(a, 1, 'fit')
includes(fitted, '+0.80 m and +1.20 m')
includes(fitted, 'Mean +' .. example.expected_control_translation .. ' m')
excludes_check(fitted)
assert(not fitted:find('Inspector Bia', 1, true), 'coaching repeated after fit')
assert(try(b, 1, 'reveal') == cold, 'one player must not unlock another player\'s reveal')
includes(try(a, 1, 'reveal', '500119.30'), '[fit|reveal]')
local reveal = try(a, 1, 'reveal')
includes(reveal, example.synthetic_check_reading .. ' +' .. example.expected_control_translation .. ' = '
    .. example.expected_check_prediction .. ' m East')
local variant = example.withheld_variants[1]
includes(reveal, 'reference ' .. variant.synthetic_reference .. ' m')
includes(reveal, 'Prediction minus reference = ' .. variant.expected_signed_residual .. ' m (west of reference)')
includes(reveal, 'not a correction')
assert(not reveal:find('Inspector Bia', 1, true), 'coaching repeated after reveal')
assert(try(a, 1, 'fit') == fitted and try(a, 1, 'reveal') == reveal, 'revealing may not change the fit')
try(b, 1, 'fit')
source = a
assert(handlers.onPlayerQuit)()
source = nil
assert(try(a, 1, 'reveal') == cold, 'leaving must clear the fitted state')
assert(try(b, 1, 'reveal') == reveal, 'leaving may not remove another player\'s state')
print('PASS private standalone control practice: Inspector Bia intro, control-only fit, separate signed reveal, player isolation and reset')

-- The second withheld alternative flips the sign without changing the fit.
excludes_check(try(a, 1, 'compare', 'pt'))
local a_fit = try(a,1,'fit')
local b_fit = try(b,1,'fit')
local en = try(a,2,'compare','en')
local pt = try(b,2,'compare','pt')
for _,v in ipairs(example.withheld_variants) do
    local signed = v.expected_signed_residual
    if signed:sub(1,1) ~= '-' then signed = '+'..signed end
    for _,msg in ipairs({en,pt}) do
        includes(msg,v.synthetic_reference..' m')
        includes(msg,signed..' m')
        includes(msg,example.expected_check_prediction..' m')
    end
end
includes(en,'opposite directions')
includes(pt,'sentidos opostos')
includes(en,'Control translation unchanged: +1.00 m')
includes(pt,'Translação de controle inalterada: +1.00 m')
assert(try(a,2,'compare')==en)
assert(try(a,1,'fit')==a_fit and try(b,1,'fit')==b_fit)
assert(try(a,1,'reveal')==reveal)
excludes_check(try(a,1,'compare','invalid'))
excludes_check(try(b,1,'compare','pt','extra'))
source=b;handlers.onPlayerQuit();source=nil
excludes_check(try(b,1,'compare'))
assert(try(a,2,'compare')==en)
print('GSA_MTA_CONTROL_WITHHELD_COMPARISON_PASS 2 2')
