-- MTA API doubles for account ownership and write failures.
local resource = assert(arg[1])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/progression.lua')
dofile(resource .. '/core/story_images.lua')
local commands, chat = {}, {}
local player = {account = {['gsa.facade.training.v1'] = 'training', ['gsa.fleet.v1'] = 'fleet'}}
local guest = {account = {guest = true}}
local another = {account = {}}
local key = 'gsa.story.hist01.v1'
local fail_write = false
local writes = 0
local report = {
    delivery_format = 'gsa_bundle_v1', format_valid = true, privacy_redacted = true,
    cell_size_m = 2, area_coverage = 0.90, valid_image_fraction = 0.80, feature_ids = {}
}
for index = 1, 20 do report.feature_ids[index] = string.format('facade_%02d', index) end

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
assert(Story.deliver(player, 'contract_hist_01', report) == 'not_started')
assert(writes == 0)

fail_write = true
assert(Story.start(player, 'calm') == 'save_failed')
assert(player.account[key] == nil)
fail_write = false
commands.gsastorystart(player, 'gsastorystart', 'calm')
assert(chat[#chat].message:find('Accepted HIST-01', 1, true))
assert(P.restore(player.account[key]).variant == 'calm')
assert(Story.deliver(player, 'training', report) == 'wrong_contract')
assert(Story.deliver(player, 'contract_hist_01', true) == 'qc_failed')
local function reject(field, bad, expected)
    local saved = report[field]
    report[field] = bad
    local outcome, qc = Story.deliver(player, 'contract_hist_01', report)
    assert(outcome == 'qc_failed' and qc.reason == expected and writes == 1)
    report[field] = saved
    return qc
end
reject('delivery_format', 'training', 'format_invalid')
reject('format_valid', false, 'format_invalid')
reject('privacy_redacted', false, 'privacy_not_redacted')
reject('cell_size_m', 1, 'coverage_limit')
reject('area_coverage', 0.8999, 'coverage_limit')
reject('area_coverage', math.huge, 'coverage_limit')
reject('valid_image_fraction', 0.7999, 'image_quality')
reject('valid_image_fraction', 0 / 0, 'image_quality')
report.feature_ids[20] = report.feature_ids[19]
local outcome, qc = Story.deliver(player, 'contract_hist_01', report)
assert(outcome == 'qc_failed' and qc.reason == 'missing_features'
    and #qc.missing == 1 and qc.missing[1] == 'facade_20')
report.feature_ids[20] = 'facade_20'
assert(writes == 1)

-- A new player element reads the same committed account data.
local reconnected = {account = player.account}
assert(Story.start(reconnected) == 'already_started')
commands.gsastory(reconnected)
assert(chat[#chat].recipient == reconnected and chat[#chat].message:find('active (calm)', 1, true))
assert(Story.deliver(another, 'contract_hist_01', report) == 'not_started')
fail_write = true
assert(Story.deliver(reconnected, 'contract_hist_01', report) == 'save_failed')
assert(P.restore(player.account[key]).state == 'active')
fail_write = false
assert(Story.deliver(reconnected, 'contract_hist_01', report) == 'settled')
assert(Story.deliver(player, 'contract_hist_01', report) == 'already_settled')
commands.gsastory(player)
assert(chat[#chat].message:find('400 Coords, 100 XP, 2 reputation. Unlocked HIST-02.', 1, true))
assert(writes == 2 and another.account[key] == nil and guest.account[key] == nil)
assert(player.account['gsa.facade.training.v1'] == 'training' and player.account['gsa.fleet.v1'] == 'fleet')

another.account[key] = 'invalid data'
assert(Story.start(another) == 'invalid_save')
assert(Story.deliver(another, 'contract_hist_01', report) == 'invalid_save')
assert(another.account[key] == 'invalid data' and writes == 2)
print('PASS MTA story boundary: image QC, recollection, account isolation, retry, reconnect and duplicate delivery')
