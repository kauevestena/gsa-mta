-- Prepared original Park Sprint activity state. No world placement, account,
-- payout, vehicle controls or mission plumbing belongs in this reducer.
GSA = GSA or {}
local Park = {}
GSA.park_sprint = Park

-- East/north metre offsets from the original start, not MTA map positions.
local gates = {{0, 0}, {44, -6.6}, {96, -0.2}, {148, -7.6}, {200, -1.4}}
local max_speed = {bicycle = 6, handcart = 2}
local gate_half_width, corridor_north, retreat_east = 2.05, 13, -12
local grid_east = -7

local function finite(v)
    return type(v) == 'number' and v == v and math.abs(v) ~= math.huge
end

local function point(v)
    return type(v) == 'table' and finite(v[1]) and finite(v[2])
end

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

-- Project the authored local offsets onto a caller-selected flat native frame.
-- Heading turns east toward north; U remains native Z. No map site is assumed.
function Park.course_frame(east_m, north_m, up_m, heading_rad)
    if not finite(east_m) or not finite(north_m) or not finite(up_m) or not finite(heading_rad) then
        return nil, 'invalid_frame'
    end
    local c, s = math.cos(heading_rad), math.sin(heading_rad)
    local function to_world(e, n, u)
        if not finite(e) or not finite(n) or not finite(u) then return nil, 'invalid_point' end
        local x, y, z = east_m + c * e - s * n, north_m + s * e + c * n, up_m + u
        if not finite(x) or not finite(y) or not finite(z) then return nil, 'invalid_point' end
        return {x, y, z}
    end
    local function from_world(x, y, z)
        if not finite(x) or not finite(y) or not finite(z) then return nil, 'invalid_point' end
        local dx, dy = x - east_m, y - north_m
        local e, n, u = c * dx + s * dy, -s * dx + c * dy, z - up_m
        if not finite(e) or not finite(n) or not finite(u) then return nil, 'invalid_point' end
        return {e, n, u}
    end
    return {to_world=to_world, from_world=from_world}
end

-- Fit a rigid horizontal frame from the authored start and finish centres.
-- The finish is 1.4 m south of the east axis; it is not an east-only marker.
-- A third, independently observed control is 4 m left of local east at start.
-- The controls establish alignment only: no player, collision or world edits.
function Park.course_visual_control(start, finish, check)
    local function point3(v)
        return type(v) == 'table' and #v == 3 and finite(v[1]) and finite(v[2]) and finite(v[3])
    end
    if not point3(start) or not point3(finish) or not point3(check) then
        return nil, 'invalid_visual_control'
    end
    local dx, dy = finish[1] - start[1], finish[2] - start[2]
    local tail = gates[#gates]
    local baseline = math.sqrt(dx^2 + dy^2)
    local authored_length = math.sqrt(tail[1]^2 + tail[2]^2)
    local tol = 0.001
    if not finite(baseline) or math.abs(baseline - authored_length) > tol or
            math.abs(finish[3] - start[3]) > tol then
        return nil, 'inconsistent_visual_baseline'
    end
    local atan2 = math.atan2 or math.atan
    local heading = atan2(dy, dx) - atan2(tail[2], tail[1])
    local frame = Park.course_frame(start[1], start[2], start[3], heading)
    local wanted = frame.to_world(0, 4, 0)
    if not wanted or math.abs(check[3] - wanted[3]) > tol or
            math.sqrt((check[1] - wanted[1])^2 + (check[2] - wanted[2])^2) > tol then
        return nil, 'inconsistent_visual_check'
    end
    local pivot = frame.to_world(100, 0, 0)
    if not pivot then return nil, 'invalid_visual_pivot' end
    return {frame=frame, model_pivot=pivot, heading_rad=heading}
end

-- Suggested ground observations for the four painted legs. The preview
-- never substitutes missing ground evidence or turns it into collision.
function Park.course_visual_ground_targets(control)
    if type(control) ~= 'table' or type(control.frame) ~= 'table' or
            type(control.frame.to_world) ~= 'function' then
        return nil, 'invalid_visual_frame'
    end
    local requests = {}
    for leg = 1, #gates - 1 do
        local a, b = gates[leg], gates[leg+1]
        local de, dn = b[1] - a[1], b[2] - a[2]
        local length = math.sqrt(de^2 + dn^2)
        -- Probe center and both shoulders twice per leg, including just
        -- inside each broad painted side. Do not sample a beveled edge.
        for _, fraction in ipairs({0.20, 0.80}) do
            for _, offset in ipairs({-2.1, 0, 2.1}) do
                local e = a[1] + de * fraction - dn / length * offset
                local n = a[2] + dn * fraction + de / length * offset
                local at = control.frame.to_world(e, n, 0)
                if not at then return nil, 'invalid_visual_frame' end
                requests[#requests+1] = at
            end
        end
    end
    return requests
end

function Park.course_visual_ground_report(control, observations)
    local expected, why = Park.course_visual_ground_targets(control)
    if not expected then return nil, why end
    if type(observations) ~= 'table' then return nil, 'no_ground_observations' end
    -- The original visible track slab is [-.210, -.170] m below the
    -- authored reference. A sample at U=0 buries all painted layers.
    -- A small margin inside the slab keeps even flat test ground from
    -- showing a floating strip or coplanar faces. This is an art fit
    -- criterion at checked locations, not a new survey/scoring rule.
    local low, high = -0.205, -0.175
    local report = {checked=0, issues={}, scope='sampled_only'}
    for i, target in ipairs(expected) do
        local p = observations[i]
        local issue
        if p == nil then
            issue = 'missing'
        elseif type(p) ~= 'table' or #p ~= 3 or
                not finite(p[1]) or not finite(p[2]) or not finite(p[3]) then
            issue = 'invalid'
        elseif (p[1]-target[1])^2 + (p[2]-target[2])^2 > 0.02^2 then
            issue = 'wrong_position'
        else
            report.checked = report.checked + 1
            local up = p[3] - target[3]
            if up < low - 1e-10 then
                issue = 'strip_above_surface'
            elseif up > high + 1e-10 then
                issue = 'insufficient_paint_clearance'
            end
        end
        if issue then report.issues[#report.issues+1] = {sample=i, reason=issue} end
    end
    report.ok = #report.issues == 0
    return report
end

-- Fresh placement descriptors; no visual dimensions reach the score reducer.
function Park.course_layout()
    local layout = {
        grid={grid_east, 0, 0}, corridor_north_limit_m=corridor_north,
        retreat_east_m=retreat_east, scored_half_width_m=gate_half_width,
        post_half_span_m=2.23, paint_width_m=4.8, markings_collide=false,
        stall_dimensions={5.6, 3.2, 2.7}, gates={},
        stalls={
            {label='CALDO DE CANA', center={22,-15,1.35}, canopy_rgb='358c7c'},
            {label='CAFÉ DO PARQUE', center={102,-15,1.35}, canopy_rgb='cb6348'},
            {label='OFICINA PEDAL', center={161,-15,1.35}, canopy_rgb='487ab0'},
        },
    }
    for i, gate in ipairs(gates) do
        local role = i == 1 and 'start' or (i == #gates and 'finish' or 'intermediate')
        local e, n = gate[1], gate[2]
        layout.gates[i] = {
            role=role, center={e, n, 0}, height_m=role == 'intermediate' and 2.8 or 4.1,
            posts={{e, n-layout.post_half_span_m, 0}, {e, n+layout.post_half_span_m, 0}},
        }
    end
    return layout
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
    local pose, phase, bank = {grid_east, 0, 0, 0}, 0, 0
    local pitch_deg, roll_deg = 0, 0
    function rider.tick(dt, throttle, brake, steer)
        local state = score.summary().state
        if state ~= 'ready' and state ~= 'riding' then return end
        throttle, brake, steer = clamp(throttle, -1, 1), clamp(brake, 0, 1), clamp(steer, -1, 1)
        local next_pose = Park.advance_bicycle(pose, {throttle, brake, steer}, dt, 1)
        local pitch = clamp((pose[4] - next_pose[4]) * 0.04, -0.14, 0.14)
        bank = Park.body_roll('bicycle', state == 'riding', pose[3], next_pose[3], dt, next_pose[4], steer, bank)
        local head_pitch, head_roll, next_phase = Park.head_attitude(0, phase, dt, pitch, bank)
        phase = next_phase
        pitch_deg, roll_deg = math.deg(head_pitch), math.deg(head_roll)
        score.step(dt, pose, next_pose, 'bicycle', pitch_deg, roll_deg, false)
        pose = next_pose
    end
    function rider.pose()
        return {pose[1], pose[2], pose[3], pose[4]}
    end
    -- A copy of the latest modeled residual, not access to run state.
    function rider.head()
        return pitch_deg, roll_deg
    end
    -- Latest modeled body bank is separate from compensated head roll.
    function rider.body_bank() return math.deg(bank) end
    rider.score = score.summary
    rider.missed_gate = score.missed_gate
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
    local missed
    function run.missed_gate()
        if not missed then return nil end
        return {index=missed.index, offset=missed.offset, half_width=gate_half_width}
    end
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
        local lateral = crosses and from[2] + (at[2] - from[2]) * fraction - target[2] or 0
        local inside = crosses and math.abs(lateral) <= gate_half_width
        if state == 'ready' then
            if not inside or not max_speed[mode] or fled then return true end
            state, platform, gate = 'riding', mode, gate + 1
            dt = dt * (1 - fraction)
        else
            if mode ~= platform or fled then state = 'lost_partner'; return true end
            if math.abs(at[2]) > corridor_north or at[1] < retreat_east then state = 'left_course'; return true end
            if crosses and not inside then
                -- The end-of-step pose is not the gate crossing position.
                missed = {index=gate+1, offset=lateral}
                state = 'missed_gate'
                return true
            end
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
