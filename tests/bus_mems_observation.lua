local path=assert(arg[1])
for _,name in ipairs({'codec','science','bus_mems_observation'}) do dofile(path..'/core/'..name..'.lua') end
local M=GSA.bus_mems_observation
local function zero()return {0,0,0}end
local function initial()return {gyro_bias={1,-2,0},accel_bias={2,-1,0},gyro_scale={1,-2,0},accel_scale={-1,2,0}}end
local function ideal(tick)return {source='original_bounded_virtual_truth_interpolation_not_observation',tick=tick,time_s=tick*.01,dt_s=.01,
    ideal_specific_force_body_mps2={2,-3,9.80665},ideal_angular_velocity_body_rps={1,-2,0}}end
local function draws()return {gyro_walk={1,-2,0},accel_walk={-1,1,0},gyro_white={-1,1,0},accel_white={2,-2,0}}end
local function near(a,b)assert(math.abs(a-b)<1e-9,tostring(a)..' vs '..tostring(b))end
local sensor=assert(M.new(initial()))
assert(not sensor.observe(ideal(2),draws()))
local a=assert(sensor.observe(ideal(1),draws()))
assert(a.sequence==0 and a.time_s==.01 and a.dt_s==.01 and a.profile=='imu_mems')
near(a.gyro_body_rps[1],.998002);near(a.gyro_body_rps[2],-1.995004)
near(a.accel_body_mps2[1],2.29795);near(a.accel_body_mps2[2],-3.25595)
near(a.accel_body_mps2[3],9.80665)
assert(a.ideal_specific_force_body_mps2==nil and a.bias==nil and a.position_enu_m==nil and a.gnss==nil)
assert(not sensor.observe(ideal(1),draws()))
local bad=draws();bad.accel_white[1]=math.huge
assert(not sensor.observe(ideal(2),bad))
local wrong=ideal(2);wrong.source='physical_witness';assert(not sensor.observe(wrong,draws()))
local b=assert(sensor.observe(ideal(2),draws()))
near(b.gyro_body_rps[1],.998004);near(b.gyro_body_rps[2],-1.995008)
near(b.accel_body_mps2[1],2.29790);near(b.accel_body_mps2[2],-3.25590)
assert(b.sequence==1 and a.sequence==0)
a.accel_body_mps2[1]=123;near(b.accel_body_mps2[1],2.29790)
assert(not M.new({}))
local clean=assert(M.new({gyro_bias=zero(),accel_bias=zero(),gyro_scale=zero(),accel_scale=zero()}))
local c=assert(clean.observe(ideal(1),{gyro_walk=zero(),accel_walk=zero(),gyro_white=zero(),accel_white=zero()}))
near(c.accel_body_mps2[1],2);near(c.gyro_body_rps[2],-2)
print('GSA_MTA_BUS_ORIGINAL_MEMS_OBSERVATION_PASS 8')
