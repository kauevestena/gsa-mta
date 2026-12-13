-- Server-owned story state. Only a trusted product service may approve a delivery.
local J = GSA.codec
local P = {}
GSA.progression = P

local mission = 'HIST-01'
local contract = 'contract_hist_01'
local successor = 'HIST-02'
local reward = {coords = 400, xp = 100, reputation = 2}
local variants = {ordinary = true, calm = true}
local states = {available = true, active = true, completed = true}

function P.new(variant)
    assert(variants[variant], 'Invalid campaign variant')
    return {schema_version = 1, mission_id = mission, variant = variant, state = 'available'}
end

function P.start(campaign)
    if campaign.state == 'completed' then return 'already_settled' end
    if campaign.state == 'active' then return 'already_started' end
    campaign.state = 'active'
    return 'started'
end

function P.skip_scene(campaign)
    if campaign.state == 'available' then return 'not_started' end
    return 'skipped'
end

function P.training_settled()
    return 'ignored'
end

function P.deliver(campaign, contract_id, qc_pass)
    if contract_id ~= contract then return 'wrong_contract' end
    if campaign.state == 'completed' then return 'already_settled' end
    if campaign.state == 'available' then return 'not_started' end
    if qc_pass ~= true then return 'qc_failed' end
    campaign.state = 'completed'
    return 'settled'
end

function P.view(campaign)
    local completed = campaign.state == 'completed'
    -- Derive rewards and the unlock from one committed state transition.
    return {
        state = campaign.state,
        story_coords = completed and reward.coords or 0,
        story_xp = completed and reward.xp or 0,
        story_reputation = completed and reward.reputation or 0,
        unlocked = completed and {successor} or {},
        vehicle_unlocks = {}
    }
end

function P.restore(raw)
    local saved = J.decode(raw)
    assert(type(saved) == 'table' and saved.schema_version == 1 and saved.mission_id == mission
        and variants[saved.variant] and states[saved.state], 'Invalid campaign save')
    local campaign = P.new(saved.variant)
    campaign.state = saved.state
    return campaign
end
