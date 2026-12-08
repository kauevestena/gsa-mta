local root = assert(arg[1])
for _, m in ipairs({'codec', 'science', 'navigation'}) do
    dofile(root .. '/core/' .. m .. '.lua')
end
local N, S = GSA.navigation, GSA.science
local function near(a, b, tol)
    assert(math.abs(a - b) <= (tol or 1e-6), tostring(a) .. ' != ' .. tostring(b))
end

-- Deterministic Park-Miller + Box-Muller RNG across Lua 5.1 and 5.4.
local r1, r2 = N.rng(42), N.rng(42)
for i = 1, 5 do
    near(r1:uniform(), r2:uniform(), 1e-12)
    near(r1:normal(), r2:normal(), 1e-12)
end
local check = N.rng(1)
near(check:uniform(), 16807 / 2147483647, 1e-12)

-- Uninitialized state rejects DMI/ZUPT and returns nil position uncertainty.
local uninit = N.new('mems')
assert(N.position_sigma_m(uninit) == nil)
assert(select(2, N.update_dmi(uninit, {speed_mps = 0, sigma_mps = 0.02})) == 'uninitialized')
assert(select(2, N.update_zupt(uninit)) == 'zupt_ineligible')

-- Analytical constant-acceleration eastbound climb with ideal IMU.
local nav = N.new('navigation')
local ax, az = 1.2, 0.4
local yaw_rad = math.pi / 2 -- facing east (CW from north)
local q_east = {0, 0, math.sin(-yaw_rad / 2), math.cos(-yaw_rad / 2)}
assert(N.update_gnss(nav, {time_s = 0, position_enu_m = {500000, 7400000, 100}, sigma_m = 0.01, solution = 'rtk_fix'}))
assert(N.update_heading(nav, yaw_rad, 0.1))
-- Specific force in ENU is {ax, 0, g + az}; rotate into east-facing body frame.
local f_body = S.rotate({-q_east[1], -q_east[2], -q_east[3], q_east[4]}, {ax, 0, N.gravity_mps2 + az})
local dt = 0.02
for step = 1, 100 do
    assert(N.predict_imu(nav, {
        time_s = step * dt,
        specific_force_body_mps2 = f_body,
        angular_rate_body_rps = {0, 0, 0},
        dmi_speed_mps = ax * step * dt
    }))
end
local T = 2.0
near(nav.position_enu_m[1], 500000 + 0.5 * ax * T * T, 1e-6)
near(nav.position_enu_m[2], 7400000, 1e-6)
near(nav.position_enu_m[3], 100 + 0.5 * az * T * T, 1e-6)
near(nav.velocity_enu_mps[1], ax * T, 1e-6)
near(nav.velocity_enu_mps[3], az * T, 1e-6)
print('PASS navigation: deterministic RNG, uninitialized guards, analytical IMU integration')

-- GNSS blackout: covariance grows monotonically; navigation grade drifts less uncertainty than MEMS.
local function runOutage(grade)
    local st = N.new(grade)
    assert(N.update_gnss(st, {time_s = 0, position_enu_m = {0, 0, 0}, sigma_m = 0.03, solution = 'rtk_fix'}))
    local s0 = N.position_sigma_m(st)
    for k = 1, 25 do
        assert(N.predict_imu(st, {
            time_s = k * 0.2,
            specific_force_body_mps2 = {0, 0, N.gravity_mps2},
            angular_rate_body_rps = {0, 0, 0},
            dmi_speed_mps = 5
        }))
        local ok, reason = N.update_gnss(st, {time_s = k * 0.2, solution = 'unavailable'})
        assert(not ok and reason == 'gnss_unavailable')
    end
    local s_mid = N.position_sigma_m(st)
    assert(s_mid > s0)
    near(N.gnss_age_s(st), 5.0, 1e-9)
    return st, s_mid
end
local st_mems, sig_mems = runOutage('mems')
local st_nav, sig_nav = runOutage('navigation')
assert(sig_nav < sig_mems)
assert(N.update_gnss(st_mems, {time_s = 5.2, position_enu_m = {0, 0, 0}, sigma_m = 0.03, solution = 'rtk_fix'}))
assert(N.position_sigma_m(st_mems) < 0.06 and N.gnss_age_s(st_mems) == 0)
print('PASS navigation: GNSS blackout covariance growth, grade comparison and fix recovery')

-- DMI dry vs wet variance and heading coupling (facing 60 deg CW from north).
local function runDmi(wet)
    local st = N.new('tactical')
    assert(N.update_gnss(st, {time_s = 0, position_enu_m = {0, 0, 0}, sigma_m = 0.03, solution = 'rtk_fix'}))
    assert(N.update_heading(st, math.pi / 3, 0.1))
    assert(N.update_dmi(st, {speed_mps = 10, sigma_mps = 0.05, wet = wet}))
    local dir = S.rotate(st.body_to_enu_xyzw, {0, 1, 0})
    near(dir[1], math.sin(math.pi / 3), 1e-6)
    near(dir[2], math.cos(math.pi / 3), 1e-6)
    -- Longitudinal velocity variance v^T P_vv v along heading.
    local P = st.P
    local var = 0
    for i = 1, 3 do for j = 1, 3 do var = var + dir[i] * P[i + 3][j + 3] * dir[j] end end
    return st.velocity_enu_mps, var
end
local v_dry, var_dry = runDmi(false)
local v_wet, var_wet = runDmi(true)
assert(v_dry[1] > 8.0 and v_dry[2] > 4.0)
assert(var_wet > var_dry * 5)

-- Stationary ZUPT eligibility (2.0 s dwell) and gravity tilt damping without yaw drift.
local st_z = N.new('tactical')
local tilt = 2 * math.pi / 180
st_z.body_to_enu_xyzw = {math.sin(tilt / 2), 0, 0, math.cos(tilt / 2)} -- 2 deg pitch error, yaw=0
assert(N.update_gnss(st_z, {time_s = 0, position_enu_m = {0, 0, 0}, sigma_m = 0.03, solution = 'rtk_fix'}))
st_z.velocity_enu_mps = {0.8, -0.4, 0.2}
for step = 1, 9 do
    assert(N.predict_imu(st_z, {
        time_s = step * 0.2,
        specific_force_body_mps2 = {0, 0, N.gravity_mps2},
        angular_rate_body_rps = {0, 0, 0},
        dmi_speed_mps = 0
    }))
end
assert(select(2, N.update_zupt(st_z)) == 'zupt_ineligible') -- 1.8 s < 2.0 s
assert(N.predict_imu(st_z, {
    time_s = 2.0,
    specific_force_body_mps2 = {0, 0, N.gravity_mps2},
    angular_rate_body_rps = {0, 0, 0},
    dmi_speed_mps = 0
}))
assert(N.update_zupt(st_z))
assert(math.sqrt(st_z.velocity_enu_mps[1]^2 + st_z.velocity_enu_mps[2]^2 + st_z.velocity_enu_mps[3]^2) < 0.01)
local up_after = S.rotate(st_z.body_to_enu_xyzw, {0, 0, 1})
assert(up_after[3] > math.cos(tilt), 'gravity correction should reduce tilt error')
local fwd_after = S.rotate(st_z.body_to_enu_xyzw, {0, 1, 0})
near(math.atan2(fwd_after[1], fwd_after[2]), 0, 1e-4)
print('PASS navigation: DMI dry/wet covariance, 2 s ZUPT eligibility and gravity tilt damping')

-- PPK RTS smoother: GNSS outage bracketed by fixes, constant-velocity truck eastbound at 5 m/s.
do
    local rng = N.rng(7)
    local st, hist = N.new('mems'), N.new_history()
    local truth = function(t) return {1000 + 5 * t, 2000, 50} end
    local sig = 0.05
    local function gnssAt(t, avail)
        local p = truth(t)
        return {time_s = t, position_enu_m = {p[1] + sig * rng:normal(), p[2] + sig * rng:normal(), p[3] + sig * rng:normal()},
            sigma_m = sig, solution = avail and 'rtk_fix' or 'unavailable'}
    end
    assert(N.update_gnss(st, gnssAt(0, true)))
    assert(N.record_predicted(hist, st) and N.record_filtered(hist, st))
    for k = 1, 150 do
        local t = k * 0.2
        assert(N.predict_imu(st, {time_s = t, specific_force_body_mps2 = {0, 0, N.gravity_mps2 + 0.1 * rng:normal()},
            angular_rate_body_rps = {0, 0, 0}, dmi_speed_mps = 5}))
        assert(N.record_predicted(hist, st))
        local outage = t > 10 and t <= 20
        N.update_gnss(st, gnssAt(t, not outage))
        assert(N.record_filtered(hist, st))
    end
    local sm = N.smooth_rts(hist)
    assert(#sm == 151)
    local sf, ss = 0, 0
    for k, e in ipairs(sm) do
        assert(e.sigma_m <= e.filtered_sigma_m + 1e-9, 'smoothed sigma exceeds filtered at ' .. k)
        local tp = truth(e.time_s)
        local f = hist.entries[k].filt.x
        sf = sf + (f[1] - tp[1])^2 + (f[2] - tp[2])^2
        ss = ss + (e.position_enu_m[1] - tp[1])^2 + (e.position_enu_m[2] - tp[2])^2
    end
    local mid = sm[76] -- t = 15 s, middle of outage
    assert(mid.sigma_m < 0.7 * mid.filtered_sigma_m, 'outage midpoint should tighten substantially')
    assert(ss < sf, 'smoothed horizontal error must be lower than filtered: ' .. ss .. ' vs ' .. sf)
    near(sm[151].sigma_m, sm[151].filtered_sigma_m, 1e-12)
    print('PASS navigation: RTS smoother tightens outage covariance and reduces error versus forward filter')
end

-- PPK replay: shared base error removed by time-matched pairs; unpaired epochs never use future/other corrections.
do
    local shared = {2, -1, 0.5}
    local rng = N.rng(11)
    local log = {grade = 'tactical', base_known_enu_m = {10, 20, 5}, base = {}, epochs = {}, pair_tolerance_s = 1e-3}
    local truth = function(t) return {1000 + 5 * t, 2000, 50} end
    for k = 0, 100 do
        local t = k * 0.2
        local p = truth(t)
        local n = {0.02 * rng:normal(), 0.02 * rng:normal(), 0.02 * rng:normal()}
        log.epochs[#log.epochs + 1] = {time_s = t,
            imu = {specific_force_body_mps2 = {0, 0, N.gravity_mps2}, angular_rate_body_rps = {0, 0, 0}, dmi_speed_mps = 5},
            gnss = {position_enu_m = {p[1] + shared[1] + n[1], p[2] + shared[2] + n[2], p[3] + shared[3] + n[3]}, sigma_m = 0.03},
            heading_rad = math.pi / 2}
        if k < 40 or k > 60 then -- 4 s base logging gap
            log.base[#log.base + 1] = {time_s = t, position_enu_m = {10 + shared[1], 20 + shared[2], 5 + shared[3]}}
        end
    end
    local sm, stats = N.ppk_process(log)
    assert(stats.paired == 80 and stats.unpaired == 21, 'pairing ' .. stats.paired .. '/' .. stats.unpaired)
    local sum = 0
    for _, e in ipairs(sm) do
        local tp = truth(e.time_s)
        sum = sum + (e.position_enu_m[1] - tp[1])^2 + (e.position_enu_m[2] - tp[2])^2
    end
    assert(math.sqrt(sum / #sm) < 0.1, 'PPK RMSE ' .. math.sqrt(sum / #sm))
    -- Deterministic rerun and no use of raw-uncorrected data.
    local sm2 = N.ppk_process(log)
    for k = 1, #sm do near(sm[k].position_enu_m[1], sm2[k].position_enu_m[1], 0) end
    -- Base present only in the future of the rover epochs: nothing may be paired.
    local fut = {grade = 'tactical', base_known_enu_m = {0, 0, 0}, pair_tolerance_s = 1e-3,
        base = {{time_s = 5, position_enu_m = {2, -1, 0.5}}}, epochs = {}}
    for k = 0, 10 do fut.epochs[#fut.epochs + 1] = {time_s = k * 0.2, gnss = {position_enu_m = {2, -1, 0.5}, sigma_m = 0.03}} end
    local _, fs = N.ppk_process(fut)
    assert(fs.paired == 0 and fs.unpaired == 11)
    print('PASS navigation: PPK replay pairs base epochs by time, rejects unpaired/future corrections, deterministic rerun')
end
