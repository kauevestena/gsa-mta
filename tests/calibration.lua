local root = assert(arg[1])
for _, m in ipairs({'codec', 'science', 'navigation', 'calibration'}) do
    dofile(root .. '/core/' .. m .. '.lua')
end
local K, N, S = GSA.calibration, GSA.navigation, GSA.science
local function near(a, b, tol)
    assert(math.abs(a - b) <= (tol or 1e-6), tostring(a) .. ' != ' .. tostring(b))
end

-- Analytical checks from modelos.md: boresight, time offset, and lever arm sensitivities.
local trajConst = {
    {time_s = 0, position_enu_m = {0, 0, 0}, body_to_map_xyzw = {0, 0, 0, 1}},
    {time_s = 2, position_enu_m = {20, 0, 0}, body_to_map_xyzw = {0, 0, 0, 1}}
}
local boreMount = K.mount_params({0, 0, 0}, {0, 0, 0.001}, 0, {0, 0, 0, 1})
local pBore = assert(K.georeference(trajConst, boreMount, {0, 100, 0}, 1.0))
near(math.abs(pBore[1] - 10), 100 * math.sin(0.001), 1e-9)

local timeMount = K.mount_params({0, 0, 0}, {0, 0, 0}, 0.02, {0, 0, 0, 1})
local pTime = assert(K.georeference(trajConst, timeMount, {0, 0, 0}, 1.0))
near(pTime[1], 10.20, 1e-9)

local leverMount = K.mount_params({0.10, 0, 0}, {0, 0, 0}, 0, {0, 0, 0, 1})
local pLever = assert(K.georeference(trajConst, leverMount, {0, 0, 0}, 0.0))
near(pLever[1], 0.10, 1e-9)
print('PASS calibration analytical checks: boresight, time offset and lever arm')

local p_invalid,why=K.georeference(trajConst,nil,{0,0,0},1)
assert(not p_invalid and why=='invalid_mount')
p_invalid,why=K.georeference(trajConst,{lever_arm_body_m={0,0,0},time_offset_s=0,sensor_to_body_xyzw={0,0,0,0}},{0,0,0},1)
assert(not p_invalid and why=='invalid_mount')
p_invalid,why=K.georeference(trajConst,leverMount,nil,1)
assert(not p_invalid and why=='invalid_sensor_point')
print('GSA_MTA_CALIBRATION_MOUNT_BOUNDARY_PASS 3')


-- 7-parameter perturbed multi-plane variable-speed recovery and revision custody.
local rig = K.new_rig('rig-car-1', {0.30, 0.0, 1.15}, {0, 0, 0, 1})
rig.physical = K.mount_params(
    {0.325, -0.020, 1.165},
    {math.rad(0.35), math.rad(-0.40), math.rad(0.45)},
    0.004,
    {0, 0, 0, 1}
)
local planes = {
    {point = {50, 0, 0}, normal = {1, 0, 0}},
    {point = {0, 40, 0}, normal = {0, 1, 0}},
    {point = {0, 0, 0}, normal = {0, 0, 1}}
}
local function makeTrajectory(t)
    -- Variable speed and curved attitude so all 7 parameters are observable.
    local x = 2 * t + 0.8 * t * t
    local y = 1.5 * math.sin(0.7 * t)
    local z = 0.3 * math.cos(0.5 * t)
    local q = K.rpy_to_quat(0.12 * math.sin(t), 0.10 * math.cos(0.8 * t), 0.4 * math.sin(0.6 * t))
    return {
        {time_s = t - 0.1, position_enu_m = {x - 0.1 * (2 + 1.6 * t), y - 0.1 * (1.05 * math.cos(0.7 * t)), z + 0.1 * (0.15 * math.sin(0.5 * t))}, body_to_map_xyzw = q},
        {time_s = t + 0.1, position_enu_m = {x + 0.1 * (2 + 1.6 * t), y + 0.1 * (1.05 * math.cos(0.7 * t)), z - 0.1 * (0.15 * math.sin(0.5 * t))}, body_to_map_xyzw = q}
    }
end
local function makeSample(t, planeIdx, sensorPt)
    local tr = makeTrajectory(t)
    local pTrue = assert(K.georeference(tr, rig.physical, sensorPt, t))
    local pl = planes[planeIdx]
    return {
        trajectory = tr,
        sensor_point_m = sensorPt,
        sensor_time_s = t,
        plane_point_enu_m = pTrue, -- lies on the physical plane with normal pl.normal
        plane_normal_enu = pl.normal
    }
end
local sensorGrid = {
    {6, 2, -1}, {-5, 8, 2}, {3, -6, 4}, {7, 5, -3},
    {-4, 7, 1}, {2, 9, -2}, {-6, -4, 3}, {5, -3, -4}
}
local train, val = {}, {}
for i = 1, 18 do
    local t = 0.5 + 0.35 * i
    local sp = sensorGrid[((i - 1) % #sensorGrid) + 1]
    train[#train + 1] = makeSample(t, ((i - 1) % 3) + 1, sp)
end
for i = 1, 6 do
    local t = 7.2 + 0.3 * i
    local sp = sensorGrid[((i + 2) % #sensorGrid) + 1]
    val[#val + 1] = makeSample(t, ((i - 1) % 3) + 1, sp)
end

-- A malformed plane observation in either fit or independent validation
-- must reject calibration, never crash or produce an approved result.
local function invalid_sample(normal, replacement)
    local row = {}
    for k,v in pairs(train[1]) do row[k]=v end
    row.plane_normal_enu=normal
    if replacement ~= nil then return replacement end
    return row
end
local invalid = {
    invalid_sample(nil), invalid_sample({1,0}), invalid_sample({'x',0,1}),
    invalid_sample({0,0,0}), invalid_sample({0/0,0,1}),
    invalid_sample({math.huge,0,1}), invalid_sample({1e308,0,0}),
    invalid_sample(nil,'bad sample')
}
for _,row in ipairs(invalid) do
    local fit, held = {}, {}
    for i,v in ipairs(train) do fit[i]=v end
    for i,v in ipairs(val) do held[i]=v end
    fit[1]=row
    local result,reason=K.solve_extrinsics(fit,val,rig.estimated,{true,true,true,true,true,true,true})
    assert(result==nil and reason=='invalid_calibration_sample')
    held[1]=row
    result,reason=K.solve_extrinsics(train,held,rig.estimated,{true,true,true,true,true,true,true})
    assert(result==nil and reason=='invalid_calibration_sample')
    assert(rig.revision==1 and not rig.inspection_recommended)
end
print('GSA_MTA_CALIBRATION_NORMAL_BOUNDARY_PASS 16')

local res = assert(K.solve_extrinsics(train, val, rig.estimated, {true, true, true, true, true, true, true}))
assert(res.approved and res.validation_rmse_m < 1e-5, 'expected tight held-out validation RMSE, got ' .. tostring(res.validation_rmse_m))
assert(K.commit_calibration(rig, res))
assert(rig.revision == 2 and not rig.inspection_recommended)
near(rig.history[1].lever_arm_body_m[1], 0.30, 1e-9)
near(rig.estimated.lever_arm_body_m[1], 0.325, 1e-5)
near(rig.estimated.boresight_rpy_rad[3], math.rad(0.45), 1e-5)
near(rig.estimated.time_offset_s, 0.004, 1e-5)
print('PASS calibration solver: 7-parameter recovery, held-out check and revision custody')

-- Degenerate configurations are rejected as unobservable_configuration.
local constSamples = {}
for i = 1, 6 do
    local sp = sensorGrid[i]
    constSamples[i] = {
        trajectory = trajConst,
        sensor_point_m = sp,
        sensor_time_s = 0.3 + 0.2 * i,
        plane_point_enu_m = assert(K.georeference(trajConst, rig.physical, sp, 0.3 + 0.2 * i)),
        plane_normal_enu = {1, 0, 0}
    }
end
local badTime, reasonTime = K.solve_extrinsics(constSamples, val, rig.estimated, {true, false, false, false, false, false, true})
assert(not badTime and reasonTime == 'unobservable_configuration')

local parallelSamples = {}
for i = 1, 8 do
    local sp = sensorGrid[i]
    local ts = 0.2 * i
    parallelSamples[i] = {
        trajectory = trajConst,
        sensor_point_m = sp,
        sensor_time_s = ts,
        plane_point_enu_m = assert(K.georeference(trajConst, rig.physical, sp, ts)),
        plane_normal_enu = {1, 0, 0}
    }
end
local badPlanes, reasonPlanes = K.solve_extrinsics(parallelSamples, val, rig.estimated, {true, true, true, false, false, false, false})
assert(not badPlanes and reasonPlanes == 'unobservable_configuration')
print('PASS calibration observability gate: constant-velocity timing and parallel-plane degeneracies rejected')

-- Impact threshold (<3 m/s ignored; >=3 m/s perturbs physical only, never estimated).
local rng = N.rng(77)
assert(not K.apply_impact(rig, rng, 2.5))
assert(not rig.inspection_recommended)
local beforeEst = rig.estimated.lever_arm_body_m[1]
assert(K.apply_impact(rig, rng, 6.0))
assert(rig.inspection_recommended)
near(rig.estimated.lever_arm_body_m[1], beforeEst, 1e-12)
assert(math.abs(rig.physical.lever_arm_body_m[1] - rig.nominal.lever_arm_body_m[1]) <= K.lever_cap_m + 1e-12)
assert(math.abs(rig.physical.time_offset_s) <= K.time_offset_cap_s + 1e-12)
print('PASS calibration impact: threshold respected and physical-only perturbation isolated from estimated')
