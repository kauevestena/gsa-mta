-- Account-backed campaign entry. Story delivery is callable only by server Lua.
local P, J, Q = GSA.progression, GSA.codec, GSA.story_images
local Story = {}
GSA.story = Story

local key = 'gsa.story.hist01.v1'

local function loadCampaign(player, variant)
    if not isElement(player) or getElementType(player) ~= 'player' then
        return nil, nil, 'player_required'
    end
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then
        return nil, nil, 'login_required'
    end
    local raw = getAccountData(account, key)
    if not raw then return P.new(variant), account end
    local ok, campaign = pcall(P.restore, raw)
    if not ok then return nil, nil, 'invalid_save' end
    return campaign, account
end

function Story.start(player, variant)
    variant = variant or 'ordinary'
    if variant ~= 'ordinary' and variant ~= 'calm' then return 'invalid_variant' end
    local campaign, account, reason = loadCampaign(player, variant)
    if not campaign then return reason end
    local outcome = P.start(campaign)
    if outcome == 'started' and not setAccountData(account, key, J.encode(campaign)) then
        return 'save_failed'
    end
    return outcome
end

function Story.deliver(player, contract, report)
    local campaign, account, reason = loadCampaign(player, 'ordinary')
    if not campaign then return reason end
    local qc = Q.evaluate(report)
    local outcome = P.deliver(campaign, contract, qc.status == 'approved')
    if outcome == 'qc_failed' then return outcome, qc end
    if outcome == 'settled' and not setAccountData(account, key, J.encode(campaign)) then
        return 'save_failed'
    end
    return outcome
end

local messages = {
    started = 'Accepted HIST-01: Commerce Street Facades.',
    already_started = 'HIST-01 is already active.',
    already_settled = 'HIST-01 has already been delivered.',
    login_required = 'Log in to save campaign progress.',
    invalid_save = 'Campaign save could not be loaded.',
    invalid_variant = 'Usage: /gsastorystart [ordinary|calm]',
    save_failed = 'Campaign save failed. Retry accepting HIST-01.'
}

local function tell(player, message)
    outputChatBox('[GSA Story] ' .. message, player, 180, 230, 255)
end

addCommandHandler('gsastorystart', function(player, _, variant)
    local outcome = Story.start(player, variant)
    if outcome ~= 'player_required' then tell(player, messages[outcome]) end
end)

addCommandHandler('gsastory', function(player)
    local campaign, _, reason = loadCampaign(player, 'ordinary')
    if not campaign then
        if reason ~= 'player_required' then tell(player, messages[reason]) end
        return
    end
    local view = P.view(campaign)
    if view.state == 'available' then
        tell(player, 'HIST-01: Commerce Street Facades is available. /gsastorystart [ordinary|calm]')
    elseif view.state == 'active' then
        tell(player, 'HIST-01 is active (' .. campaign.variant .. '). Story facade delivery is pending implementation.')
    else
        tell(player, string.format('HIST-01 complete. %d Coords, %d XP, %d reputation. Unlocked %s.',
            view.story_coords, view.story_xp, view.story_reputation, view.unlocked[1]))
    end
end)
