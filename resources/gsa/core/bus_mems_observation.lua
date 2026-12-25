-- Original Level 3 IMU observation equation. Replay supplies explicit unit
-- draws; no claim of matching the original seeded RNG sequence or a native sensor.
local M={}
GSA.bus_mems_observation=M
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function vector(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function scaled(v,s)return {v[1]*s,v[2]*s,v[3]*s} end
local function valid_draws(d,keys)
    if type(d)~='table' then return false end
    for _,key in ipairs(keys) do if not vector(d[key]) then return false end end
    return true
end
local initial_keys={'gyro_bias','accel_bias','gyro_scale','accel_scale'}
local sample_keys={'gyro_walk','accel_walk','gyro_white','accel_white'}
-- Fork a private sensor transaction without disclosing its latent error state.
-- The old and trial closures each replace their bias arrays on success.
local function build(gb,ab,gs,as,tick)
    local sensor={}
    sensor.fork=function()return build(gb,ab,gs,as,tick)end
    sensor.observe=function(ideal,draws)
        if type(ideal)~='table' or ideal.source~='original_bounded_virtual_truth_interpolation_not_observation'
            or ideal.tick~=tick or ideal.time_s~=tick*.01 or ideal.dt_s~=.01
            or not vector(ideal.ideal_specific_force_body_mps2)
            or not vector(ideal.ideal_angular_velocity_body_rps)
            or not valid_draws(draws,sample_keys) then return nil,'invalid_mems_epoch_or_draws' end
        local ng,na,gyro,accel={},{},{},{}
        local sqrt_dt=math.sqrt(ideal.dt_s)
        for k=1,3 do
            ng[k]=gb[k]+draws.gyro_walk[k]*(.002*.01*sqrt_dt)
            na[k]=ab[k]+draws.accel_walk[k]*(.05*.01*sqrt_dt)
            gyro[k]=(1+gs[k])*ideal.ideal_angular_velocity_body_rps[k]+ng[k]+.005*draws.gyro_white[k]
            accel[k]=(1+as[k])*ideal.ideal_specific_force_body_mps2[k]+na[k]+.1*draws.accel_white[k]
        end
        if not vector(ng) or not vector(na) or not vector(gyro) or not vector(accel) then return nil,'nonfinite_mems_result' end
        local row={source='modeled_mems_observation_not_native_sensor',profile='imu_mems',
            sequence=tick-1,time_s=ideal.time_s,dt_s=ideal.dt_s,
            accel_body_mps2=accel,gyro_body_rps=gyro}
        gb,ab,tick=ng,na,tick+1
        return row
    end
    return sensor
end

function M.new(initial)
    if not valid_draws(initial,initial_keys) then return nil,'invalid_initial_mems_draws' end
    return build(scaled(initial.gyro_bias,.002),scaled(initial.accel_bias,.05),
        scaled(initial.gyro_scale,.001),scaled(initial.accel_scale,.001),1)
end
return M
