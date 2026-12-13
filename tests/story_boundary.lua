-- MTA API doubles for account ownership and write failures.
local resource = assert(arg[1])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/progression.lua')
local commands, chat = {}, {}
local player = {account = {['gsa.facade.training.v1'] = 'training', ['gsa.fleet.v1'] = 'fleet'}}
local guest = {account = {guest = true}}
local another = {account = {}}
local key = 'gsa.story.hist01.v1'
local fail_write = false
local writes = 0

function addCommandHandler(name, handler) commands[name] = handler end
function isElement(element) return type(element) == 'table' end
function getElementType() return 'player' end
function getPlayerAccount(element) return element.account end
function isGuestAccount(account) return account.guest == true end
function getAccountData(account, name) return account[name] or false end
function setAccountData(account, name, value)
    if fail_write then return false end
    account[name] = value
    writes = writes + 1
    return true
end
function outputChatBox(message, recipient)
    chat[#chat + 1] = {message = message, recipient = recipient}
end

dofile(resource .. '/server/story.lua')
local Story, P = GSA.story, GSA.progression
assert(commands.gsastory and commands.gsastorystart)
assert(Story.start(false) == 'player_required' and Story.start(guest) == 'login_required')
assert(Story.start(player, 'invalid') == 'invalid_variant')
commands.gsastory(player)
assert(chat[1].recipient == player and chat[1].message:find('is available', 1, true))
assert(Story.deliver(player, 'contract_hist_01', true) == 'not_started')
assert(writes == 0)

fail_write = true
assert(Story.start(player, 'calm') == 'save_failed')
assert(player.account[key] == nil)
fail_write = false
commands.gsastorystart(player, 'gsastorystart', 'calm')
assert(chat[#chat].message:find('Accepted HIST-01', 1, true))
assert(P.restore(player.account[key]).variant == 'calm')
assert(Story.deliver(player, 'training', true) == 'wrong_contract')
assert(Story.deliver(player, 'contract_hist_01', false) == 'qc_failed')
assert(writes == 1)

-- A new player element reads the same committed account data.
local reconnected = {account = player.account}
assert(Story.start(reconnected) == 'already_started')
commands.gsastory(reconnected)
assert(chat[#chat].recipient == reconnected and chat[#chat].message:find('active (calm)', 1, true))
assert(Story.deliver(another, 'contract_hist_01', true) == 'not_started')
fail_write = true
assert(Story.deliver(reconnected, 'contract_hist_01', true) == 'save_failed')
assert(P.restore(player.account[key]).state == 'active')
fail_write = false
assert(Story.deliver(reconnected, 'contract_hist_01', true) == 'settled')
assert(Story.deliver(player, 'contract_hist_01', true) == 'already_settled')
commands.gsastory(player)
assert(chat[#chat].message:find('400 Coords, 100 XP, 2 reputation. Unlocked HIST-02.', 1, true))
assert(writes == 2 and another.account[key] == nil and guest.account[key] == nil)
assert(player.account['gsa.facade.training.v1'] == 'training' and player.account['gsa.fleet.v1'] == 'fleet')

another.account[key] = 'invalid data'
assert(Story.start(another) == 'invalid_save')
assert(Story.deliver(another, 'contract_hist_01', true) == 'invalid_save')
assert(another.account[key] == 'invalid data' and writes == 2)
print('PASS MTA story boundary: private account state, write failures, reconnect, duplicate delivery and training isolation')
