-- HIST-10 countdown, reduced from authoritative simulation observations.
-- A completed countdown returns a commit request, never a protected scan.
GSA = GSA or {}
local T = {}
GSA.port_works_transfer = T

local DURATION = 4
local STOP_SPEED = 0.5
local TOLERANCE = 0.000001
local START = {accepted = true, collecting = true, rework = true}

local function finite(x)
    return type(x) == 'number' and x == x and x > -math.huge and x < math.huge
end

local function pad(index)
    return index == 0 or index == 1
end

function T.advance(active, observation)
    if active ~= nil and (type(active) ~= 'table' or not pad(active.pad)
            or not finite(active.remaining_s) or active.remaining_s <= TOLERANCE
            or active.remaining_s > DURATION) then
        return nil, 'invalid_state'
    end
    if type(observation) ~= 'table' then return nil, 'invalid_observation' end
    local begin = observation.op == 'begin'
    if not begin and observation.op ~= 'tick' then return nil, 'invalid_observation' end
    if begin and active ~= nil then return active, 'already_running' end
    if not begin and active == nil then return nil, 'idle' end
    if not finite(observation.speed_mps) or not finite(observation.pending)
            or observation.pending < 0 or observation.pending % 1 ~= 0
            or type(observation.mms_mode) ~= 'boolean' then
        return nil, 'invalid_observation'
    end

    local stopped = math.abs(observation.speed_mps) <= STOP_SPEED and observation.mms_mode
    if begin then
        if not pad(observation.pad) then return nil, 'not_at_pad' end
        if observation.pending == 0 then return nil, 'nothing_pending' end
        if not stopped then return nil, 'stop_required' end
        if observation.contract_state == 'expired' then return nil, 'expired' end
        if not START[observation.contract_state] then return nil, 'invalid_state' end
        return {pad = observation.pad, remaining_s = DURATION}, 'started'
    end

    if not finite(observation.dt_s) or observation.dt_s < 0
            or not finite(observation.now_s) or not finite(observation.expires_s)
            or type(observation.active_snapshot) ~= 'boolean' then
        return nil, 'invalid_observation'
    end
    if observation.pad ~= active.pad or not stopped or observation.pending == 0
            or not observation.active_snapshot or observation.now_s > observation.expires_s then
        return nil, 'interrupted'
    end
    local remaining = active.remaining_s - observation.dt_s
    if remaining > TOLERANCE then return {pad = active.pad, remaining_s = remaining}, 'running' end
    return nil, 'request_commit', active.pad
end
