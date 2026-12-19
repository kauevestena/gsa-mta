-- Server-owned story state. Only a trusted product service may approve a delivery.
local J = GSA.codec
local P = {}
GSA.progression = P

local missions = {
    ['HIST-01'] = {contract = 'contract_hist_01', successor = 'HIST-02'},
    ['HIST-02'] = {contract = 'contract_hist_02', successor = 'HIST-03',
        prerequisite = 'HIST-01', vehicle = 'bicycle'},
    ['HIST-03'] = {contract = 'contract_hist_03', successor = 'HIST-04',
        prerequisite = 'HIST-02', vehicle = 'scooter', reward = {coords = 700, xp = 125, reputation = 2}},
    ['HIST-04'] = {contract = 'contract_hist_04', prerequisite = 'HIST-03', vehicle = 'car',
        sectors = {'port', 'waterfront'}, reward = {coords = 900, xp = 180, reputation = 10}}
}
local default_reward = {coords = 400, xp = 100, reputation = 2}
local variants = {ordinary = true, calm = true}
local states = {available = true, active = true, completed = true}

function P.new(variant, mission_id)
    mission_id = mission_id or 'HIST-01'
    assert(variants[variant], 'Invalid campaign variant')
    assert(missions[mission_id], 'Unknown campaign mission')
    return {schema_version = 1, mission_id = mission_id, variant = variant, state = 'available'}
end

function P.prerequisite(mission_id)
    return missions[mission_id].prerequisite
end

function P.is_unlocked(mission_id, previous)
    local prerequisite = P.prerequisite(mission_id)
    return not prerequisite or (previous ~= nil and previous.mission_id == prerequisite and previous.state == 'completed')
end

function P.start(campaign, previous)
    if not P.is_unlocked(campaign.mission_id, previous) then return 'mission_locked' end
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
    if contract_id ~= missions[campaign.mission_id].contract then return 'wrong_contract' end
    if campaign.state == 'completed' then return 'already_settled' end
    if campaign.state == 'available' then return 'not_started' end
    if qc_pass ~= true then return 'qc_failed' end
    campaign.state = 'completed'
    return 'settled'
end

function P.view(campaign)
    local mission = missions[campaign.mission_id]
    local reward = mission.reward or default_reward
    local completed = campaign.state == 'completed'
    -- Derive rewards and the unlock from one committed state transition.
    local view = {
        state = campaign.state,
        story_coords = completed and reward.coords or 0,
        story_xp = completed and reward.xp or 0,
        story_reputation = completed and reward.reputation or 0,
        unlocked = completed and {mission.successor} or {},
        vehicle_unlocks = completed and mission.vehicle and {mission.vehicle} or {}
    }
    if mission.sectors then
        view.act_1_complete = completed
        view.sector_unlocks = {}
        if completed then
            for index, sector in ipairs(mission.sectors) do view.sector_unlocks[index] = sector end
        end
    end
    return view
end

function P.restore(raw)
    local saved = J.decode(raw)
    assert(type(saved) == 'table' and saved.schema_version == 1 and missions[saved.mission_id]
        and variants[saved.variant] and states[saved.state], 'Invalid campaign save')
    local campaign = P.new(saved.variant, saved.mission_id)
    campaign.state = saved.state
    -- Preserve the additive clock on ordinary drainage saves. Its own
    -- reader validates it; legacy campaigns still have exactly no clock.
    if campaign.mission_id == 'HIST-02' and campaign.variant == 'ordinary' then
        campaign.drainage_calendar = saved.drainage_calendar
    end
    return campaign
end
