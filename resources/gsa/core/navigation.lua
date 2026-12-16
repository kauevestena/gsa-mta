-- Integrated navigation core: deterministic RNG, IMU attitude, 6-state Kalman, DMI and ZUPT.
-- Estimation consumes sensor measurements and declared controls only, never engine truth.
GSA = GSA or {}
local N = {}
GSA.navigation = N
local S = GSA.science

N.gravity_mps2 = 9.80665
N.grades = {
    mems = {q = 0.1, gyro_sigma = 0.005, accel_sigma = 0.1},
    tactical = {q = 0.01, gyro_sigma = 0.001, accel_sigma = 0.03},
    navigation = {q = 0.001, gyro_sigma = 0.0002, accel_sigma = 0.01}
}

local function finite(x) return type(x) == 'number' and x == x and math.abs(x) < math.huge end
local function vec3(v) return type(v) == 'table' and #v == 3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function copy3(v) return {v[1], v[2], v[3]} end
local function dot3(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function norm3(a) return math.sqrt(dot3(a, a)) end
local function unit3(a)
    local n = norm3(a)
    if not finite(n) or n <= 1e-12 then return nil end
    return {a[1] / n, a[2] / n, a[3] / n}
end
local function unitq(q)
    local n = math.sqrt(q[1]^2 + q[2]^2 + q[3]^2 + q[4]^2)
    assert(finite(n) and n > 1e-12, 'zero quaternion')
    return {q[1] / n, q[2] / n, q[3] / n, q[4] / n}
end
local function midpoint_quat(a, b)
    local d = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4]
    local sign = d < 0 and -1 or 1
    return unitq({a[1] + sign * b[1], a[2] + sign * b[2], a[3] + sign * b[3], a[4] + sign * b[4]})
end
local function exp_quat(omega, dt)
    local angle = norm3(omega) * dt
    if angle < 1e-12 then
        return unitq({0.5 * omega[1] * dt, 0.5 * omega[2] * dt, 0.5 * omega[3] * dt, 1})
    end
    local half = 0.5 * angle
    local s = math.sin(half) / angle * dt
    return {omega[1] * s, omega[2] * s, omega[3] * s, math.cos(half)}
end
local function quat_to_mat(q)
    q = unitq(q)
    local x, y, z, w = q[1], q[2], q[3], q[4]
    return {
        {1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)},
        {2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)},
        {2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)}
    }
end

local function zeros(rows, cols)
    local m = {}
    for i = 1, rows do
        m[i] = {}
        for j = 1, cols do m[i][j] = 0 end
    end
    return m
end
local function diag6(pos_var, vel_var)
    local m = zeros(6, 6)
    for i = 1, 3 do m[i][i] = pos_var; m[i + 3][i + 3] = vel_var end
    return m
end
local function inv3(m)
    local a, b, c = m[1][1], m[1][2], m[1][3]
    local d, e, f = m[2][1], m[2][2], m[2][3]
    local g, h, k = m[3][1], m[3][2], m[3][3]
    local c11, c12, c13 = e * k - f * h, f * g - d * k, d * h - e * g
    local c21, c22, c23 = c * h - b * k, a * k - c * g, b * g - a * h
    local c31, c32, c33 = b * f - c * e, c * d - a * f, a * e - b * d
    local det = a * c11 + b * c12 + c * c13
    if not finite(det) or math.abs(det) <= 1e-18 then return nil end
    return {
        {c11 / det, c21 / det, c31 / det},
        {c12 / det, c22 / det, c32 / det},
        {c13 / det, c23 / det, c33 / det}
    }
end

-- Joseph-form 3-axis Kalman update on state position (offset=0) or velocity (offset=3).
local function kalman_update(state, offset, z, R3)
    local P = state.P
    local S_mat = zeros(3, 3)
    for r = 1, 3 do
        for c = 1, 3 do
            S_mat[r][c] = P[offset + r][offset + c] + R3[r][c]
        end
    end
    local S_inv = inv3(S_mat)
    if not S_inv then return false, 'singular_innovation' end
    local K = zeros(6, 3)
    for i = 1, 6 do
        for c = 1, 3 do
            local sum = 0
            for k = 1, 3 do sum = sum + P[i][offset + k] * S_inv[k][c] end
            K[i][c] = sum
        end
    end
    local x = {
        state.position_enu_m[1], state.position_enu_m[2], state.position_enu_m[3],
        state.velocity_enu_mps[1], state.velocity_enu_mps[2], state.velocity_enu_mps[3]
    }
    local y = {z[1] - x[offset + 1], z[2] - x[offset + 2], z[3] - x[offset + 3]}
    for i = 1, 6 do
        for c = 1, 3 do x[i] = x[i] + K[i][c] * y[c] end
    end
    state.position_enu_m = {x[1], x[2], x[3]}
    state.velocity_enu_mps = {x[4], x[5], x[6]}

    local A = zeros(6, 6)
    for i = 1, 6 do
        A[i][i] = 1
        for c = 1, 3 do A[i][offset + c] = A[i][offset + c] - K[i][c] end
    end
    local AP = zeros(6, 6)
    for i = 1, 6 do
        for j = 1, 6 do
            local sum = 0
            for k = 1, 6 do sum = sum + A[i][k] * P[k][j] end
            AP[i][j] = sum
        end
    end
    local KR = zeros(6, 3)
    for i = 1, 6 do
        for j = 1, 3 do
            local sum = 0
            for k = 1, 3 do sum = sum + K[i][k] * R3[k][j] end
            KR[i][j] = sum
        end
    end
    local P_next = zeros(6, 6)
    for i = 1, 6 do
        for j = i, 6 do
            local sum = 0
            for k = 1, 6 do sum = sum + AP[i][k] * A[j][k] end
            for k = 1, 3 do sum = sum + KR[i][k] * K[j][k] end
            P_next[i][j] = sum
            P_next[j][i] = sum
        end
    end
    state.P = P_next
    return true
end

-- Deterministic Park-Miller LCG + Box-Muller normal generator (exact in IEEE-754 double).
function N.rng(seed)
    local s = math.floor(math.abs(tonumber(seed) or 1))
    s = (s - 1) % 2147483646 + 1
    local spare
    local r = {}
    function r:uniform()
        s = (s * 16807) % 2147483647
        return s / 2147483647
    end
    function r:normal()
        if spare ~= nil then
            local z = spare
            spare = nil
            return z
        end
        local u1 = self:uniform()
        local u2 = self:uniform()
        local mag = math.sqrt(-2 * math.log(u1))
        local theta = 2 * math.pi * u2
        spare = mag * math.sin(theta)
        return mag * math.cos(theta)
    end
    return r
end

function N.new(grade_name)
    local name = grade_name or 'mems'
    local grade = assert(N.grades[name], 'unknown IMU grade: ' .. tostring(name))
    return {
        grade_name = name,
        grade = grade,
        initialized = false,
        position_enu_m = nil,
        velocity_enu_mps = nil,
        body_to_enu_xyzw = {0, 0, 0, 1},
        heading_observed = false,
        P = nil,
        time_s = nil,
        last_gnss_time_s = nil,
        zupt_dwell_s = 0,
        last_dmi_speed_mps = nil
    }
end

function N.predict_imu(state, obs)
    if type(obs) ~= 'table' or not finite(obs.time_s)
        or not vec3(obs.specific_force_body_mps2) or not vec3(obs.angular_rate_body_rps) then
        return false, 'invalid_imu_observation'
    end
    if state.time_s and obs.time_s < state.time_s then
        return false, 'nonmonotone_time'
    end
    if not state.time_s then
        state.time_s = obs.time_s
        return true
    end
    local dt = obs.time_s - state.time_s
    local q_prev = state.body_to_enu_xyzw
    local q_next = unitq(S.compose_rotation(q_prev, exp_quat(obs.angular_rate_body_rps, dt)))

    local w_norm = norm3(obs.angular_rate_body_rps)
    local f_norm = norm3(obs.specific_force_body_mps2)
    local imu_still = w_norm < 0.01 and math.abs(f_norm - N.gravity_mps2) < 0.1
    local speed = finite(obs.dmi_speed_mps) and math.abs(obs.dmi_speed_mps)
        or state.last_dmi_speed_mps
        or (state.initialized and norm3(state.velocity_enu_mps))
        or math.huge
    if imu_still and speed < 0.05 then
        state.zupt_dwell_s = state.zupt_dwell_s + dt
    else
        state.zupt_dwell_s = 0
    end

    -- Gravity roll/pitch correction only when stationary; never alters yaw.
    if imu_still and dt > 0 then
        local u_est = unit3(S.rotate(q_next, obs.specific_force_body_mps2))
        if u_est then
            local ax = {u_est[2], -u_est[1], 0}
            local sin_a = norm3(ax)
            local ang = math.atan2(sin_a, u_est[3])
            if sin_a > 1e-12 and ang > 1e-12 then
                local alpha = 1 - math.exp(-dt / 2)
                local half = 0.5 * alpha * ang
                local s = math.sin(half) / sin_a
                local q_tilt = {ax[1] * s, ax[2] * s, 0, math.cos(half)}
                q_next = unitq(S.compose_rotation(q_tilt, q_next))
            end
        end
    end

    if state.initialized and dt > 0 then
        local q_mid = midpoint_quat(q_prev, q_next)
        local a_enu = S.sub(S.rotate(q_mid, obs.specific_force_body_mps2), {0, 0, N.gravity_mps2})
        local p, v = state.position_enu_m, state.velocity_enu_mps
        local half_dt2 = 0.5 * dt * dt
        state.position_enu_m = {
            p[1] + v[1] * dt + half_dt2 * a_enu[1],
            p[2] + v[2] * dt + half_dt2 * a_enu[2],
            p[3] + v[3] * dt + half_dt2 * a_enu[3]
        }
        state.velocity_enu_mps = {
            v[1] + dt * a_enu[1],
            v[2] + dt * a_enu[2],
            v[3] + dt * a_enu[3]
        }
        local P = state.P
        local P_next = zeros(6, 6)
        local q_psd = state.grade.q
        local q_pp = q_psd * dt * dt * dt / 3
        local q_pv = q_psd * dt * dt / 2
        local q_vv = q_psd * dt
        for i = 1, 3 do
            for j = i, 3 do
                local pp = P[i][j] + dt * (P[i][j + 3] + P[i + 3][j]) + dt * dt * P[i + 3][j + 3]
                local pv = P[i][j + 3] + dt * P[i + 3][j + 3]
                local vp = P[i + 3][j] + dt * P[i + 3][j + 3]
                local vv = P[i + 3][j + 3]
                if i == j then
                    pp = pp + q_pp
                    pv = pv + q_pv
                    vp = vp + q_pv
                    vv = vv + q_vv
                end
                P_next[i][j] = pp; P_next[j][i] = pp
                P_next[i][j + 3] = pv; P_next[j + 3][i] = pv
                P_next[i + 3][j] = vp; P_next[j][i + 3] = vp
                P_next[i + 3][j + 3] = vv; P_next[j + 3][i + 3] = vv
            end
        end
        state.P = P_next
    end

    state.body_to_enu_xyzw = q_next
    state.time_s = obs.time_s
    return true
end

function N.update_gnss(state, obs)
    if type(obs) ~= 'table' or not finite(obs.time_s) then
        return false, 'invalid_gnss_observation'
    end
    if state.time_s and obs.time_s < state.time_s then
        return false, 'nonmonotone_time'
    end
    if obs.solution == 'unavailable' or not vec3(obs.position_enu_m) or not finite(obs.sigma_m) or obs.sigma_m <= 0 then
        return false, 'gnss_unavailable'
    end
    if not state.initialized then
        state.position_enu_m = copy3(obs.position_enu_m)
        state.velocity_enu_mps = {0, 0, 0}
        state.P = diag6(obs.sigma_m * obs.sigma_m, 25.0)
        state.initialized = true
        state.time_s = state.time_s or obs.time_s
        state.last_gnss_time_s = obs.time_s
        return true
    end
    local var = obs.sigma_m * obs.sigma_m
    local ok, err = kalman_update(state, 0, obs.position_enu_m, {{var, 0, 0}, {0, var, 0}, {0, 0, var}})
    if ok then
        state.last_gnss_time_s = obs.time_s
        if not state.time_s or obs.time_s > state.time_s then state.time_s = obs.time_s end
    end
    return ok, err
end

function N.update_heading(state, heading_cw_from_north_rad, dt)
    if not finite(heading_cw_from_north_rad) then return false, 'invalid_heading' end
    local fwd = S.rotate(state.body_to_enu_xyzw, {0, 1, 0})
    if fwd[1] * fwd[1] + fwd[2] * fwd[2] < 1e-8 then return false, 'vertical_attitude' end
    local psi_est = math.atan2(fwd[1], fwd[2])
    local dpsi = (heading_cw_from_north_rad - psi_est + math.pi) % (2 * math.pi) - math.pi
    local alpha = (not state.heading_observed) and 1 or (1 - math.exp(-math.max(0, dt or 0.2) / 2))
    local half = -0.5 * alpha * dpsi
    local qz = {0, 0, math.sin(half), math.cos(half)}
    state.body_to_enu_xyzw = unitq(S.compose_rotation(qz, state.body_to_enu_xyzw))
    state.heading_observed = true
    return true
end

function N.update_dmi(state, obs)
    if type(obs) ~= 'table' or not finite(obs.speed_mps) or not finite(obs.sigma_mps) or obs.sigma_mps <= 0 then
        return false, 'invalid_dmi_observation'
    end
    state.last_dmi_speed_mps = math.abs(obs.speed_mps)
    if not state.initialized then return false, 'uninitialized' end
    local v_enu = S.rotate(state.body_to_enu_xyzw, {0, obs.speed_mps, 0})
    local lat_var = (obs.lateral_sigma_mps or 2.0)^2
    local long_var = (obs.sigma_mps^2) * (obs.wet and 25 or 1)
    local vert_var = (obs.vertical_sigma_mps or 2.0)^2
    local R_b2e = quat_to_mat(state.body_to_enu_xyzw)
    local diag_b = {lat_var, long_var, vert_var}
    local R3 = zeros(3, 3)
    for i = 1, 3 do
        for j = i, 3 do
            local sum = 0
            for k = 1, 3 do sum = sum + R_b2e[i][k] * diag_b[k] * R_b2e[j][k] end
            R3[i][j] = sum; R3[j][i] = sum
        end
    end
    return kalman_update(state, 3, v_enu, R3)
end

function N.update_zupt(state)
    if not state.initialized or state.zupt_dwell_s < 2.0 then
        return false, 'zupt_ineligible'
    end
    local var = 0.01 * 0.01
    local applied, why = kalman_update(state, 3, {0, 0, 0}, {{var, 0, 0}, {0, var, 0}, {0, 0, var}})
    if applied and finite(state.time_s) then state.last_zupt_time_s = state.time_s end
    return applied, why
end

-- The tunnel only gets observation timestamps, never the navigation pose.
-- An attempted or merely eligible correction must not refresh this witness.
function N.stationary_evidence(state)
    if not state.initialized or not finite(state.time_s) or not finite(state.last_zupt_time_s) then
        return nil
    end
    return {estimate_time_s=state.time_s, last_zupt_time_s=state.last_zupt_time_s}
end

function N.position_sigma_m(state)
    if not state.initialized or not state.P then return nil end
    local P = state.P
    return math.sqrt(math.max(0, P[1][1] + P[2][2] + P[3][3]))
end

function N.gnss_age_s(state)
    if not state.time_s or not state.last_gnss_time_s then return nil end
    return state.time_s - state.last_gnss_time_s
end

-- Post-processing (PPK) Rauch-Tung-Striebel smoother over position/velocity.
-- history = N.new_history(); after predict_imu call N.record_predicted, after all updates N.record_filtered.
function N.new_history() return {entries = {}} end

local function snapshot(state)
    local P = {}
    for i = 1, 6 do P[i] = {}; for j = 1, 6 do P[i][j] = state.P[i][j] end end
    return {
        x = {state.position_enu_m[1], state.position_enu_m[2], state.position_enu_m[3],
            state.velocity_enu_mps[1], state.velocity_enu_mps[2], state.velocity_enu_mps[3]},
        P = P
    }
end

function N.record_predicted(history, state)
    if not state.initialized then return false, 'uninitialized' end
    local last = history.entries[#history.entries]
    if last and state.time_s < last.time_s then return false, 'nonmonotone_time' end
    local snap = snapshot(state)
    history.entries[#history.entries + 1] = {time_s = state.time_s, pred = snap}
    return true
end

function N.record_filtered(history, state)
    local e = history.entries[#history.entries]
    if not e or not state.initialized then return false, 'no_epoch' end
    e.filt = snapshot(state)
    return true
end

local function inv6(m)
    local n = 6
    local a = {}
    for i = 1, n do
        a[i] = {}
        for j = 1, n do a[i][j] = m[i][j]; a[i][n + j] = (i == j) and 1 or 0 end
    end
    for c = 1, n do
        local piv = c
        for r = c + 1, n do if math.abs(a[r][c]) > math.abs(a[piv][c]) then piv = r end end
        if not finite(a[piv][c]) or math.abs(a[piv][c]) < 1e-14 then return nil end
        a[c], a[piv] = a[piv], a[c]
        local d = a[c][c]
        for j = 1, 2 * n do a[c][j] = a[c][j] / d end
        for r = 1, n do
            if r ~= c then
                local f = a[r][c]
                if f ~= 0 then for j = 1, 2 * n do a[r][j] = a[r][j] - f * a[c][j] end end
            end
        end
    end
    local out = {}
    for i = 1, n do out[i] = {}; for j = 1, n do out[i][j] = a[i][n + j] end end
    return out
end

-- Returns an array of {time_s, position_enu_m, velocity_enu_mps, sigma_m, filtered_sigma_m} per epoch.
function N.smooth_rts(history)
    local E = history.entries
    local n = #E
    if n == 0 then return {} end
    for k = 1, n do assert(E[k].filt, 'epoch ' .. k .. ' has no filtered state') end
    local xs, Ps = {}, {}
    xs[n] = E[n].filt.x
    Ps[n] = E[n].filt.P
    for k = n - 1, 1, -1 do
        local f, nxt = E[k].filt, E[k + 1]
        local dt = nxt.time_s - E[k].time_s
        local Pp_inv = inv6(nxt.pred.P)
        if not Pp_inv then
            xs[k], Ps[k] = f.x, f.P
        else
            -- C = Pf * F^T * Ppred^-1 with F = [[I, dt I], [0, I]]
            local FT = zeros(6, 6)
            for i = 1, 6 do FT[i][i] = 1 end
            for i = 1, 3 do FT[i + 3][i] = dt end
            local PfFT = zeros(6, 6)
            for i = 1, 6 do for j = 1, 6 do
                local sum = 0
                for m = 1, 6 do sum = sum + f.P[i][m] * FT[m][j] end
                PfFT[i][j] = sum
            end end
            local C = zeros(6, 6)
            for i = 1, 6 do for j = 1, 6 do
                local sum = 0
                for m = 1, 6 do sum = sum + PfFT[i][m] * Pp_inv[m][j] end
                C[i][j] = sum
            end end
            local dx = {}
            for i = 1, 6 do dx[i] = xs[k + 1][i] - nxt.pred.x[i] end
            local x = {}
            for i = 1, 6 do
                local sum = f.x[i]
                for j = 1, 6 do sum = sum + C[i][j] * dx[j] end
                x[i] = sum
            end
            local dP = zeros(6, 6)
            for i = 1, 6 do for j = 1, 6 do dP[i][j] = Ps[k + 1][i][j] - nxt.pred.P[i][j] end end
            local CdP = zeros(6, 6)
            for i = 1, 6 do for j = 1, 6 do
                local sum = 0
                for m = 1, 6 do sum = sum + C[i][m] * dP[m][j] end
                CdP[i][j] = sum
            end end
            local P = zeros(6, 6)
            for i = 1, 6 do for j = i, 6 do
                local sum = f.P[i][j]
                for m = 1, 6 do sum = sum + CdP[i][m] * C[j][m] end
                P[i][j] = sum; P[j][i] = sum
            end end
            xs[k], Ps[k] = x, P
        end
    end
    local out = {}
    for k = 1, n do
        local P, F = Ps[k], E[k].filt.P
        out[k] = {
            time_s = E[k].time_s,
            position_enu_m = {xs[k][1], xs[k][2], xs[k][3]},
            velocity_enu_mps = {xs[k][4], xs[k][5], xs[k][6]},
            sigma_m = math.sqrt(math.max(0, P[1][1] + P[2][2] + P[3][3])),
            filtered_sigma_m = math.sqrt(math.max(0, F[1][1] + F[2][2] + F[3][3]))
        }
    end
    return out
end

-- PPK replay from a raw log. Rerunning is a pure function of the log (no random draws, no engine truth).
-- log = {grade, base_known_enu_m, base = {{time_s, position_enu_m}}, pair_tolerance_s,
--        epochs = {{time_s, imu = {specific_force_body_mps2, angular_rate_body_rps, dmi_speed_mps},
--                   gnss = {position_enu_m, sigma_m}, heading_rad}}}
-- A base epoch corrects a rover epoch only when their times match within pair_tolerance_s;
-- unpaired epochs are treated as GNSS unavailable (never interpolated, extrapolated or taken from the future).
function N.ppk_process(log)
    assert(type(log) == 'table' and vec3(log.base_known_enu_m) and type(log.base) == 'table'
        and type(log.epochs) == 'table', 'invalid ppk log')
    local tol = log.pair_tolerance_s or 1e-3
    local st, hist = N.new(log.grade or 'tactical'), N.new_history()
    local stats = {paired = 0, unpaired = 0}
    local bi = 1
    local prev_t
    for _, e in ipairs(log.epochs) do
        local t = e.time_s
        if prev_t and e.imu then
            local ok, why = N.predict_imu(st, {time_s = t, specific_force_body_mps2 = e.imu.specific_force_body_mps2,
                angular_rate_body_rps = e.imu.angular_rate_body_rps, dmi_speed_mps = e.imu.dmi_speed_mps})
            assert(ok, why)
        end
        prev_t = t
        while log.base[bi] and log.base[bi].time_s < t - tol do bi = bi + 1 end
        local b = log.base[bi]
        local gnss = {time_s = t, solution = 'unavailable'}
        if e.gnss and b and math.abs(b.time_s - t) <= tol and vec3(b.position_enu_m) then
            local c = S.sub(b.position_enu_m, log.base_known_enu_m)
            gnss = {time_s = t, position_enu_m = S.sub(e.gnss.position_enu_m, c), sigma_m = e.gnss.sigma_m, solution = 'ppk_fix'}
            stats.paired = stats.paired + 1
        elseif e.gnss then
            stats.unpaired = stats.unpaired + 1
        end
        N.update_gnss(st, gnss)
        if st.initialized then
            if finite(e.heading_rad) then N.update_heading(st, e.heading_rad, 0.2) end
            if e.imu and finite(e.imu.dmi_speed_mps) then N.update_dmi(st, {speed_mps = e.imu.dmi_speed_mps, sigma_mps = 0.02}) end
            N.record_predicted(hist, st)
            N.record_filtered(hist, st)
        end
    end
    return N.smooth_rts(hist), stats
end

-- Step a teaching GNSS/IMU/DMI/ZUPT tracker from a sampled trajectory state.
-- Acquisition may supply true sample inputs; the returned estimate never copies true position directly.
function N.track_sample(tracker, sample)
    assert(type(tracker) == 'table' and type(sample) == 'table', 'invalid tracker sample')
    tracker.rng = tracker.rng or N.rng(tracker.seed or 2026)
    tracker.nav = tracker.nav or N.new('tactical')
    local rng = tracker.rng
    local prev = tracker.previous
    local t = assert(sample.time_s)
    local pos = assert(sample.position_enu_m)
    local vel = sample.velocity_enu_mps or {0, 0, 0}
    local q_sample = sample.body_to_enu_xyzw
    if not q_sample then
        local h = sample.heading_rad or 0
        q_sample = {0, 0, math.sin(-0.5 * h), math.cos(-0.5 * h)}
    end
    q_sample = unitq(q_sample)
    local heading = sample.heading_rad
    if not finite(heading) then
        local fwd = S.rotate(q_sample, {0, 1, 0})
        heading = math.atan2(fwd[1], fwd[2])
    end

    if prev and (prev.key ~= sample.key or t <= prev.time_s or t - prev.time_s > 1.0
        or norm3(S.sub(pos, prev.position_enu_m)) > 20) then
        tracker.nav = N.new('tactical')
        prev = nil
    end

    local nav = tracker.nav
    local dt = 0.2
    if prev then
        dt = math.max(0.02, math.min(1.0, t - prev.time_s))
        local a_enu = S.scale(S.sub(vel, prev.velocity_enu_mps), 1 / dt)
        local f_enu = S.add(a_enu, {0, 0, N.gravity_mps2})
        local q_conj = {-q_sample[1], -q_sample[2], -q_sample[3], q_sample[4]}
        local f_body = S.rotate(q_conj, f_enu)
        local grade = nav.grade
        local f_meas = {
            f_body[1] + grade.accel_sigma * rng:normal(),
            f_body[2] + grade.accel_sigma * rng:normal(),
            f_body[3] + grade.accel_sigma * rng:normal()
        }
        local prev_conj = {-prev.body_to_enu_xyzw[1], -prev.body_to_enu_xyzw[2], -prev.body_to_enu_xyzw[3], prev.body_to_enu_xyzw[4]}
        local dq = S.compose_rotation(prev_conj, q_sample)
        local v_norm = math.sqrt(dq[1]^2 + dq[2]^2 + dq[3]^2)
        local omega = {0, 0, 0}
        if v_norm > 1e-12 then
            local ang = 2 * math.atan2(v_norm, math.abs(dq[4]))
            if dq[4] < 0 then ang = -ang end
            local scale_w = (ang / dt) / v_norm
            omega = {dq[1] * scale_w, dq[2] * scale_w, dq[3] * scale_w}
        end
        local w_meas = {
            omega[1] + grade.gyro_sigma * rng:normal(),
            omega[2] + grade.gyro_sigma * rng:normal(),
            omega[3] + grade.gyro_sigma * rng:normal()
        }
        N.predict_imu(nav, {
            time_s = t,
            specific_force_body_mps2 = f_meas,
            angular_rate_body_rps = w_meas,
            dmi_speed_mps = norm3(vel)
        })
    end

    local sigma_m = sample.sigma_m or 0.025
    local gnss_pos = {
        pos[1] + sigma_m * rng:normal(),
        pos[2] + sigma_m * rng:normal(),
        pos[3] + sigma_m * rng:normal()
    }
    N.update_gnss(nav, {time_s = t, position_enu_m = gnss_pos, sigma_m = sigma_m, solution = 'rtk_fix'})
    N.update_heading(nav, heading + 0.004 * rng:normal(), dt)
    local v_body = S.rotate({-q_sample[1], -q_sample[2], -q_sample[3], q_sample[4]}, vel)
    N.update_dmi(nav, {speed_mps = v_body[2] + 0.02 * rng:normal(), sigma_mps = 0.02})
    if nav.zupt_dwell_s >= 2.0 then N.update_zupt(nav) end

    tracker.previous = {
        time_s = t,
        position_enu_m = copy3(pos),
        velocity_enu_mps = copy3(vel),
        body_to_enu_xyzw = q_sample,
        key = sample.key
    }
    local est_fwd = S.rotate(nav.body_to_enu_xyzw, {0, 1, 0})
    return {
        position_enu_m = copy3(nav.position_enu_m),
        body_to_enu_xyzw = {nav.body_to_enu_xyzw[1], nav.body_to_enu_xyzw[2], nav.body_to_enu_xyzw[3], nav.body_to_enu_xyzw[4]},
        heading_rad = math.atan2(est_fwd[1], est_fwd[2]),
        sigma_m = N.position_sigma_m(nav)
    }
end
