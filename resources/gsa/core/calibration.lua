-- MMS mount calibration and impact-perturbation core (F13 / MMS-04).
-- Physical and estimated parameters remain separate; calibration uses observable residuals only.
GSA = GSA or {}
local K = {}
GSA.calibration = K
local S = GSA.science

K.impact_threshold_mps = 3.0
K.lever_cap_m = 0.03
K.boresight_cap_rad = math.rad(0.5)
K.time_offset_cap_s = 0.005
K.validation_limit_m = 0.05

local paramScales = {0.1, 0.1, 0.1, 0.01, 0.01, 0.01, 0.01}

local function finite(x) return type(x) == 'number' and x == x and math.abs(x) < math.huge end
local function vec3(v) return type(v) == 'table' and #v == 3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function copy3(v) return {v[1], v[2], v[3]} end
local function dot3(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function norm3(a) return math.sqrt(dot3(a, a)) end
local function unit3(a)
    if not vec3(a) then return nil end
    local n = norm3(a)
    if not finite(n) or n <= 1e-12 then return nil end
    return {a[1] / n, a[2] / n, a[3] / n}
end
local function unitq(q)
    local n = math.sqrt(q[1]^2 + q[2]^2 + q[3]^2 + q[4]^2)
    assert(finite(n) and n > 1e-12, 'zero quaternion')
    return {q[1] / n, q[2] / n, q[3] / n, q[4] / n}
end
local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end

function K.rpy_to_quat(roll_rad, pitch_rad, yaw_rad)
    assert(finite(roll_rad) and finite(pitch_rad) and finite(yaw_rad), 'invalid rpy angles')
    local rx, py, yz = 0.5 * roll_rad, 0.5 * pitch_rad, 0.5 * yaw_rad
    local qx = {math.sin(rx), 0, 0, math.cos(rx)}
    local qy = {0, math.sin(py), 0, math.cos(py)}
    local qz = {0, 0, math.sin(yz), math.cos(yz)}
    return unitq(S.compose_rotation(qz, S.compose_rotation(qy, qx)))
end

function K.mount_params(lever_arm_body_m, boresight_rpy_rad, time_offset_s, nominal_sensor_to_body_xyzw)
    assert(vec3(lever_arm_body_m), 'invalid lever arm')
    local rpy = boresight_rpy_rad or {0, 0, 0}
    assert(vec3(rpy), 'invalid boresight')
    local dt = time_offset_s or 0
    assert(finite(dt), 'invalid time offset')
    local nom = nominal_sensor_to_body_xyzw or {0, 0, 0, 1}
    assert(type(nom) == 'table' and #nom == 4, 'invalid nominal quaternion')
    local q_nom = unitq(nom)
    local q_bore = K.rpy_to_quat(rpy[1], rpy[2], rpy[3])
    return {
        lever_arm_body_m = copy3(lever_arm_body_m),
        boresight_rpy_rad = copy3(rpy),
        time_offset_s = dt,
        nominal_sensor_to_body_xyzw = q_nom,
        sensor_to_body_xyzw = unitq(S.compose_rotation(q_bore, q_nom))
    }
end

local function copyMount(m)
    return {
        lever_arm_body_m = copy3(m.lever_arm_body_m),
        boresight_rpy_rad = copy3(m.boresight_rpy_rad),
        time_offset_s = m.time_offset_s,
        nominal_sensor_to_body_xyzw = {m.nominal_sensor_to_body_xyzw[1], m.nominal_sensor_to_body_xyzw[2],
            m.nominal_sensor_to_body_xyzw[3], m.nominal_sensor_to_body_xyzw[4]},
        sensor_to_body_xyzw = {m.sensor_to_body_xyzw[1], m.sensor_to_body_xyzw[2],
            m.sensor_to_body_xyzw[3], m.sensor_to_body_xyzw[4]}
    }
end

function K.new_rig(id, lever_arm_body_m, nominal_sensor_to_body_xyzw)
    assert(type(id) == 'string' and #id > 0, 'invalid rig id')
    local nominal = K.mount_params(lever_arm_body_m, {0, 0, 0}, 0, nominal_sensor_to_body_xyzw)
    return {
        id = id,
        nominal = copyMount(nominal),
        physical = copyMount(nominal),
        estimated = copyMount(nominal),
        revision = 1,
        history = {[1] = copyMount(nominal)},
        inspection_recommended = false
    }
end

function K.georeference(trajectory, mount, sensor_point_m, sensor_time_s)
    if type(mount)~='table' then return nil,'invalid_mount' end
    return S.transform({
        trajectory = trajectory,
        estimated_time_offset_s = mount.time_offset_s,
        lever_arm_body_m = mount.lever_arm_body_m,
        sensor_to_body_xyzw = mount.sensor_to_body_xyzw,
        sensor_point_m = sensor_point_m
    }, sensor_time_s)
end

-- Only perturbs rig.physical for impacts >= 3 m/s; estimated mount and history never move.
function K.apply_impact(rig, rng, delta_v_mps)
    assert(type(rig) == 'table' and rig.physical and rig.nominal, 'invalid rig')
    assert(type(rng) == 'table' and type(rng.uniform) == 'function', 'invalid rng')
    if not finite(delta_v_mps) or delta_v_mps < 0 then return false, 'invalid_impact' end
    if delta_v_mps < K.impact_threshold_mps then return false end
    local scale = math.min(1.0, (delta_v_mps - 2.0) / 6.0)
    local nom = rig.nominal
    local phys = rig.physical
    local lever = {}
    local rpy = {}
    for i = 1, 3 do
        local dl = (phys.lever_arm_body_m[i] - nom.lever_arm_body_m[i]) + (2 * rng:uniform() - 1) * K.lever_cap_m * scale
        lever[i] = nom.lever_arm_body_m[i] + clamp(dl, -K.lever_cap_m, K.lever_cap_m)
        local dr = phys.boresight_rpy_rad[i] + (2 * rng:uniform() - 1) * K.boresight_cap_rad * scale
        rpy[i] = clamp(dr, -K.boresight_cap_rad, K.boresight_cap_rad)
    end
    local dt = clamp(phys.time_offset_s + (2 * rng:uniform() - 1) * K.time_offset_cap_s * scale,
        -K.time_offset_cap_s, K.time_offset_cap_s)
    rig.physical = K.mount_params(lever, rpy, dt, nom.nominal_sensor_to_body_xyzw)
    rig.inspection_recommended = true
    return true
end

local function mountToVec(m)
    return {
        m.lever_arm_body_m[1], m.lever_arm_body_m[2], m.lever_arm_body_m[3],
        m.boresight_rpy_rad[1], m.boresight_rpy_rad[2], m.boresight_rpy_rad[3],
        m.time_offset_s
    }
end

local function vecToMount(v, nom_q)
    return K.mount_params({v[1], v[2], v[3]}, {v[4], v[5], v[6]}, v[7], nom_q)
end

local function evalResiduals(samples, mount)
    local r = {}
    local sse = 0
    for i, s in ipairs(samples) do
        if type(s) ~= "table" then return nil, "invalid_calibration_sample" end
        local n = unit3(s.plane_normal_enu)
        if not n or not vec3(s.plane_point_enu_m) or not vec3(s.sensor_point_m) or not finite(s.sensor_time_s) then
            return nil, 'invalid_calibration_sample'
        end
        local p_est, err = K.georeference(s.trajectory, mount, s.sensor_point_m, s.sensor_time_s)
        if not p_est then return nil, err or 'outside_trajectory' end
        local d = dot3(n, S.sub(p_est, s.plane_point_enu_m))
        r[i] = d
        sse = sse + d * d
    end
    return r, nil, sse
end

local function checkObservability(J, activeIdx, m, k)
    local A = {}
    for c1 = 1, k do
        A[c1] = {}
        local s1 = paramScales[activeIdx[c1]]
        for c2 = 1, k do
            local s2 = paramScales[activeIdx[c2]]
            local sum = 0
            for i = 1, m do sum = sum + (J[i][c1] * s1) * (J[i][c2] * s2) end
            A[c1][c2] = sum
        end
    end
    local maxDiag = 0
    for c = 1, k do if A[c][c] > maxDiag then maxDiag = A[c][c] end end
    if maxDiag <= 1e-18 then return false end
    local L = {}
    for c = 1, k do L[c] = {} end
    for c = 1, k do
        local sum = A[c][c]
        for j = 1, c - 1 do sum = sum - L[c][j] * L[c][j] end
        if sum <= 1e-6 * maxDiag then return false end
        L[c][c] = math.sqrt(sum)
        for r = c + 1, k do
            local off = A[r][c]
            for j = 1, c - 1 do off = off - L[r][j] * L[c][j] end
            L[r][c] = off / L[c][c]
        end
    end
    return true
end

local function solveLinear(M, b, k)
    local A = {}
    local rhs = {}
    for i = 1, k do
        A[i] = {}
        for j = 1, k do A[i][j] = M[i][j] end
        rhs[i] = b[i]
    end
    for col = 1, k do
        local pivotRow, pivotVal = col, math.abs(A[col][col])
        for row = col + 1, k do
            if math.abs(A[row][col]) > pivotVal then pivotRow, pivotVal = row, math.abs(A[row][col]) end
        end
        if pivotVal <= 1e-18 then return nil end
        if pivotRow ~= col then
            A[col], A[pivotRow] = A[pivotRow], A[col]
            rhs[col], rhs[pivotRow] = rhs[pivotRow], rhs[col]
        end
        local inv = 1 / A[col][col]
        for row = col + 1, k do
            local f = A[row][col] * inv
            for j = col, k do A[row][j] = A[row][j] - f * A[col][j] end
            rhs[row] = rhs[row] - f * rhs[col]
        end
    end
    local x = {}
    for i = k, 1, -1 do
        local sum = rhs[i]
        for j = i + 1, k do sum = sum - A[i][j] * x[j] end
        x[i] = sum / A[i][i]
    end
    return x
end

function K.solve_extrinsics(samples, validation, initial_mount, solve_mask)
    if type(samples) ~= 'table' or type(validation) ~= 'table' or #validation < 3 then
        return nil, 'insufficient_samples'
    end
    local mask = solve_mask or {true, true, true, true, true, true, false}
    local activeIdx = {}
    for idx = 1, 7 do if mask[idx] then activeIdx[#activeIdx + 1] = idx end end
    local k = #activeIdx
    local m = #samples
    if k == 0 or m < k then return nil, 'insufficient_samples' end

    local baseVec = mountToVec(initial_mount)
    local nom_q = initial_mount.nominal_sensor_to_body_xyzw
    local theta = {}
    for c = 1, k do theta[c] = baseVec[activeIdx[c]] end

    local function buildMount(th)
        local full = {}
        for idx = 1, 7 do full[idx] = baseVec[idx] end
        for c = 1, k do full[activeIdx[c]] = th[c] end
        return vecToMount(full, nom_q)
    end

    local function jacobian(th, r0)
        local J = {}
        for i = 1, m do J[i] = {} end
        for c = 1, k do
            local h = math.max(1e-8, 1e-6 * math.abs(th[c]))
            local cand = {}
            for j = 1, k do cand[j] = th[j] end
            cand[c] = cand[c] + h
            local rp, err = evalResiduals(samples, buildMount(cand))
            if not rp then return nil, err end
            for i = 1, m do J[i][c] = (rp[i] - r0[i]) / h end
        end
        return J
    end

    local mount = buildMount(theta)
    local r, err, sse = evalResiduals(samples, mount)
    if not r then return nil, err end
    local J, jerr = jacobian(theta, r)
    if not J then return nil, jerr end
    if not checkObservability(J, activeIdx, m, k) then
        return nil, 'unobservable_configuration'
    end

    local lambda = 1e-3
    local converged = false
    local iterations = 0
    for iter = 1, 50 do
        iterations = iter
        local A, g = {}, {}
        for c1 = 1, k do
            A[c1] = {}
            local s1 = paramScales[activeIdx[c1]]
            local gsum = 0
            for i = 1, m do gsum = gsum + (J[i][c1] * s1) * r[i] end
            g[c1] = -gsum
            for c2 = 1, k do
                local s2 = paramScales[activeIdx[c2]]
                local sum = 0
                for i = 1, m do sum = sum + (J[i][c1] * s1) * (J[i][c2] * s2) end
                A[c1][c2] = sum
            end
        end
        local accepted = false
        for _ = 1, 16 do
            local M = {}
            for c1 = 1, k do
                M[c1] = {}
                for c2 = 1, k do M[c1][c2] = A[c1][c2] end
                M[c1][c1] = M[c1][c1] + lambda * math.max(1e-6, A[c1][c1])
            end
            local step = solveLinear(M, g, k)
            if step then
                local cand = {}
                for c = 1, k do cand[c] = theta[c] + paramScales[activeIdx[c]] * step[c] end
                local candMount = buildMount(cand)
                local rc, _, sse_c = evalResiduals(samples, candMount)
                if rc and sse_c < sse then
                    local rel = (sse - sse_c) / math.max(1e-12, sse)
                    theta = cand
                    mount = candMount
                    r = rc
                    sse = sse_c
                    lambda = math.max(1e-12, lambda / 10)
                    accepted = true
                    if rel < 1e-8 then converged = true; break end
                    J = assert(jacobian(theta, r))
                    break
                end
            end
            lambda = lambda * 10
            if lambda > 1e12 then break end
        end
        if converged or not accepted then break end
    end

    local r_val, val_err, val_sse = evalResiduals(validation, mount)
    if not r_val then return nil, val_err end
    local train_rmse = math.sqrt(sse / m)
    local val_rmse = math.sqrt(val_sse / #validation)
    return {
        mount = mount,
        train_rmse_m = train_rmse,
        validation_rmse_m = val_rmse,
        iterations = iterations,
        converged = converged,
        approved = val_rmse <= K.validation_limit_m
    }
end

function K.commit_calibration(rig, result)
    assert(type(rig) == 'table' and rig.history, 'invalid rig')
    if not result or not result.approved or not result.mount then
        return false, 'calibration_unapproved'
    end
    rig.revision = rig.revision + 1
    local committed = copyMount(result.mount)
    rig.estimated = copyMount(committed)
    rig.history[rig.revision] = committed
    rig.inspection_recommended = false
    return true
end
