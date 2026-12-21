-- Original prepared stress inputs only: no hazards, inventory, camera or account access.
local maximum, recovery, corn_points, cooldown, escape_hold, epsilon = 100, 5, 30, 10, 5, 1e-9
local delta = {horn = 10, pothole = 15, dog = 20, fireworks = 25}

local function finite(value)
    return type(value) == 'number' and value == value and value < math.huge and value > -math.huge
end

local function restore(state)
    if type(state) ~= 'table' or not finite(state.stress) or state.stress < 0 or state.stress > maximum
        or not finite(state.cooldown_s) or state.cooldown_s < 0 or state.cooldown_s > cooldown
        or not finite(state.max_hold_s) or state.max_hold_s < 0 or not finite(state.retreat_count)
        or state.retreat_count < 0 or state.retreat_count ~= math.floor(state.retreat_count)
        or type(state.fled) ~= 'boolean' or state.injured ~= false
        or (state.fled and (state.stress < maximum or state.max_hold_s < escape_hold - epsilon or state.retreat_count < 1)) then
        return nil, 'invalid_gimbalina_state'
    end
    return {stress = state.stress, cooldown_s = state.cooldown_s, max_hold_s = state.max_hold_s,
        fled = state.fled, retreat_count = state.retreat_count, injured = false}
end

local function apply(state, event)
    local next_state, problem = restore(state)
    if not next_state then return nil, problem end
    if type(event) ~= 'table' then return nil, 'invalid_gimbalina_event' end
    local fed
    if event.op == 'startle' and delta[event.kind] then
        if not next_state.fled then
            next_state.stress = math.min(maximum, next_state.stress + delta[event.kind])
        end
    elseif event.op == 'corn' then
        fed = not next_state.fled and next_state.cooldown_s == 0
        if fed then
            next_state.stress = math.max(0, next_state.stress - corn_points)
            next_state.max_hold_s = 0
            next_state.cooldown_s = cooldown
        end
    elseif event.op == 'tick' and finite(event.elapsed_s) and event.elapsed_s > 0
        and type(event.resting) == 'boolean' then
        local seconds = event.elapsed_s
        next_state.cooldown_s = math.max(0, next_state.cooldown_s - seconds)
        if not next_state.fled then
            if event.resting then next_state.stress = math.max(0, next_state.stress - recovery * seconds) end
            if next_state.stress >= maximum - epsilon then
                next_state.max_hold_s = next_state.max_hold_s + seconds
                if next_state.max_hold_s >= escape_hold - epsilon then
                    next_state.fled = true
                    next_state.retreat_count = next_state.retreat_count + 1
                end
            else
                next_state.max_hold_s = 0
            end
        end
    elseif event.op == 'office' then
        next_state.stress, next_state.cooldown_s, next_state.max_hold_s, next_state.fled = 0, 0, 0, false
    else
        return nil, 'invalid_gimbalina_event'
    end
    return next_state, nil, fed
end

GSA.gimbalinaRecovery = {apply = apply, restore = restore}
