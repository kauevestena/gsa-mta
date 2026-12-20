-- Prepared original Park Sprint activity state. No world placement, account,
-- payout, vehicle controls or mission plumbing belongs in this reducer.
GSA = GSA or {}
local Park = {}
GSA.park_sprint = Park

-- East/north metre offsets from the original start, not MTA map positions.
local gates = {{0, 0}, {44, -6.6}, {96, -0.2}, {148, -7.6}, {200, -1.4}}
local max_speed = {bicycle = 6, handcart = 2}

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) ~= math.huge
end

local function point(v)
    return type(v) == 'table' and finite(v[1]) and finite(v[2])
end

function Park.medal_limits(mode)
    local speed = max_speed[mode]
    if not speed then return nil end
    local time = 200 / (speed * 1.9)
    return math.ceil(time * 1.12), math.ceil(time * 1.32)
end

function Park.new()
    -- Keep all counters private; reports are copies, never a write handle.
    local state, medal, platform = 'ready', 'none', nil
    local seconds, gate, samples, stable = 0, 0, 0, 0
    local run = {}
    function run.summary()
        return {state=state, medal=medal, seconds=seconds, gate=gate, samples=samples, stable=stable}
    end
    function run.step(dt, from, at, mode, pitch, roll, fled)
        if state ~= 'ready' and state ~= 'riding' then return true end
        if not finite(dt) or dt < 0 or not point(from) or not point(at) or type(mode) ~= 'string' or
                not finite(pitch) or not finite(roll) or type(fled) ~= 'boolean' then
            return false, 'invalid_step'
        end
        local target = gates[gate + 1]
        local crosses = from[1] < target[1] and at[1] >= target[1]
        local fraction = crosses and (target[1] - from[1]) / (at[1] - from[1]) or 0
        local inside = crosses and math.abs(from[2] + (at[2] - from[2]) * fraction - target[2]) <= 2.05
        if state == 'ready' then
            if not inside or not max_speed[mode] or fled then return true end
            state, platform, gate = 'riding', mode, gate + 1
            dt = dt * (1 - fraction)
        else
            if mode ~= platform or fled then state = 'lost_partner'; return true end
            if math.abs(at[2]) > 13 or at[1] < -12 then state = 'left_course'; return true end
            if crosses and not inside then state = 'missed_gate'; return true end
            if inside then
                gate = gate + 1
                if gate == #gates then dt = dt * fraction end
            end
        end
        seconds = seconds + dt
        if dt > 0 then
            samples = samples + 1
            if math.abs(pitch) <= 5 and math.abs(roll) <= 5 then stable = stable + 1 end
        end
        if gate ~= #gates then return true end
        if samples > 0 and stable / samples < 0.95 then state = 'unsteady'; return true end
        local gold, silver = Park.medal_limits(mode)
        state = 'finished'
        medal = seconds <= gold and 'gold' or (seconds <= silver and 'silver' or 'bronze')
        return true
    end
    return run
end
