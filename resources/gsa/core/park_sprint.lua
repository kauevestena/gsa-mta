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

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

-- Positive-duration prepared ticks, with heading/phase in radians and speed in m/s.
function Park.body_roll(mode, riding, old_heading, heading, dt, speed, steer, old_bank)
    if mode ~= 'bicycle' or not riding then
        return clamp(0.03 * steer * math.abs(speed), -0.14, 0.14)
    end
    local delta, tau = heading - old_heading, 2 * math.pi
    local wrapped = math.fmod(delta, tau)
    -- IEEE remainder rounds quotient ties to even; ordinary modulo does not.
    if math.abs(wrapped) > math.pi or
            (math.abs(wrapped) == math.pi and math.floor(math.abs(delta) / tau) % 2 == 1) then
        wrapped = wrapped - (wrapped < 0 and -tau or tau)
    end
    local lean = math.atan(speed * (wrapped / dt) / 9.80665)
    return old_bank + (lean - old_bank) * (1 - math.exp(-dt / 0.085))
end

-- Prepared stress is supplied after any rest or startle updates. The residual
-- is in radians; convert to degrees only at the existing score boundary.
function Park.head_attitude(stress, phase, dt, body_pitch, body_roll)
    local tau = 2 * math.pi
    phase = (phase + tau * 4.5 * dt) % tau
    local amplitude = math.rad(5) * clamp((stress - 60) / 40, 0, 1)
    local compensation = math.rad(45)
    return body_pitch - clamp(body_pitch, -compensation, compensation) + amplitude * math.sin(phase),
        body_roll - clamp(body_roll, -compensation, compensation) + 0.7 * amplitude * math.cos(phase), phase
end

-- Flat, contact-free original bicycle integrator. Input state is prepared
-- by the caller; no GTA engine steering, accounts, saves, or rewards here.
function Park.advance_bicycle(pose, input, dt, grip)
    local speed = pose[4]
    local multiplier = 1.9
    local cap, accel, brake, turn = 6 * multiplier, 6 * multiplier, 10 * multiplier, 2.8
    local authority = 0.45 + 0.55 * math.min(1, math.abs(speed) / 0.5)
    local heading = (pose[3] + input[3] * turn * grip * authority * dt + math.pi) % (2 * math.pi) - math.pi
    if input[2] > 0 then
        speed = (speed < 0 and -1 or 1) * math.max(0, math.abs(speed) - brake * grip * input[2] * dt)
    elseif math.abs(input[1]) > 1e-6 then
        speed = clamp(speed + accel * grip * input[1] * dt, -0.5 * cap, cap)
    else
        speed = (speed < 0 and -1 or 1) * math.max(0, math.abs(speed) - brake * 0.45 * dt)
    end
    return {pose[1] + math.cos(heading) * speed * dt, pose[2] + math.sin(heading) * speed * dt, heading, speed}
end

-- A disposable dry practice witness, not a registered command or client run.
function Park.new_bicycle_preview()
    local rider, score = {}, Park.new()
    local pose, phase, bank = {-7, 0, 0, 0}, 0, 0
    function rider.tick(dt, throttle, brake, steer)
        local state = score.summary().state
        if state ~= 'ready' and state ~= 'riding' then return end
        throttle, brake, steer = clamp(throttle, -1, 1), clamp(brake, 0, 1), clamp(steer, -1, 1)
        local next_pose = Park.advance_bicycle(pose, {throttle, brake, steer}, dt, 1)
        local pitch = clamp((pose[4] - next_pose[4]) * 0.04, -0.14, 0.14)
        bank = Park.body_roll('bicycle', state == 'riding', pose[3], next_pose[3], dt, next_pose[4], steer, bank)
        local head_pitch, head_roll, next_phase = Park.head_attitude(0, phase, dt, pitch, bank)
        phase = next_phase
        score.step(dt, pose, next_pose, 'bicycle', math.deg(head_pitch), math.deg(head_roll), false)
        pose = next_pose
    end
    function rider.pose()
        return {pose[1], pose[2], pose[3], pose[4]}
    end
    rider.score = score.summary
    return rider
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
