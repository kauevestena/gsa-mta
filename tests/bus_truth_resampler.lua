local path=assert(arg[1])
for _,name in ipairs({'codec','science','bus_truth_resampler'}) do dofile(path..'/core/'..name..'.lua') end
local M=GSA.bus_truth_resampler
local function witness(ms,delta,position,velocity,heading)
    return {pose_source='native_game_vehicle_truth_not_navigation_or_shutter',
        physical_clock={source='native_server_tick_not_sensor_epoch',elapsed_ms=ms,delta_ms=delta},
        physical_pose={position_enu_m=position,velocity_enu_mps=velocity,heading_cw_from_north_rad=heading}}
end
local function near(a,b)assert(math.abs(a-b)<1e-8,tostring(a)..' vs '..tostring(b))end
local s=assert(M.new(witness(0,nil,{0,0,0},{0,0,0},0)))
local rows=assert(s.advance(witness(25,25,{0,.025,0},{0,.05,0},0)))
assert(#rows==2 and rows[1].tick==1 and rows[2].tick==2)
near(rows[1].time_s,.01);near(rows[1].position_enu_m[2],.01);near(rows[1].velocity_enu_mps[2],.02)
near(rows[1].ideal_specific_force_body_mps2[1],2);near(rows[1].ideal_specific_force_body_mps2[2],0)
near(rows[1].ideal_specific_force_body_mps2[3],9.80665)
assert(not rows[1].gnss_due and not rows[1].dmi_due and rows[1].accel_body_mps2==nil and rows[1].gyro_body_rps==nil)
local more=assert(s.advance(witness(40,15,{0,.04,0},{0,.08,0},0)))
assert(#more==2 and more[1].tick==3 and more[2].tick==4)
rows[1].position_enu_m[2]=999
local gap=assert(s.advance(witness(200,160,{0,.2,0},{0,.4,0},0)))
assert(#gap==16 and gap[1].tick==5 and gap[16].tick==20 and gap[16].gnss_due and not gap[16].dmi_due)
near(gap[16].position_enu_m[2],.2)
local bad,why=s.advance(witness(451,251,{0,.451,0},{0,.902,0},0))
assert(not bad and why=='physical_gap_exceeds_original_bound')
assert(not s.advance(witness(200,0,{0,0,0},{0,0,0},0)))
assert(not s.advance(witness(220,10,{0,0,0},{0,0,0},0)))
local after=assert(s.advance(witness(450,250,{0,.45,0},{0,.9,0},0)))
assert(#after==25 and after[1].tick==21 and after[25].tick==45)
local turning=assert(M.new(witness(0,nil,{0,0,0},{0,0,0},math.rad(359))))
local t=assert(turning.advance(witness(20,20,{0,0,0},{0,0,0},math.rad(1))))
near(t[1].ideal_angular_velocity_body_rps[3],-math.rad(2)/.02)
local heading=GSA.science.rotate(t[1].body_to_map_xyzw,{1,0,0})
near(heading[1],0);near(heading[2],1)
assert(not M.new(witness(1,1,{0,0,0},{0,0,0},0)))
assert(not M.new(witness(0,nil,{0,0,0},{0,math.huge,0},0)))
-- Identical endpoint position and velocity do not prove the path between.
-- 10 m/s and 10 + 0.2*sin(4*pi*t) m/s both cover 5 m in 0.5 s
-- with speed 10 m/s at both ends, but the latter hides +/-0.8*pi m/s^2.
-- The virtual resampler must reject this gap, not invent 50 IMU samples.
local hidden=assert(M.new(witness(0,nil,{0,0,0},{10,0,0},math.pi/2)))
local g,reason=hidden.advance(witness(500,500,{5,0,0},{10,0,0},math.pi/2))
assert(g==nil and reason=='physical_gap_exceeds_original_bound')
local recovered=assert(hidden.advance(witness(250,250,{2.5,0,0},{10,0,0},math.pi/2)))
assert(#recovered==25 and recovered[1].tick==1 and recovered[25].tick==25)
-- Within a genuine bounded turn, rotate each ideal body increment back
-- using that virtual epoch's own interpolated attitude. ENU delta-v closes
-- exactly, without claiming that any between-endpoint acceleration was sensed.
local start_v={10,0,0}
local angle=10/25*.25
local end_v={10*math.cos(angle),10*math.sin(angle),0}
local arc=assert(M.new(witness(0,nil,{0,0,0},start_v,math.pi/2)))
local curve=assert(arc.advance(witness(250,250,{25*math.sin(angle),25*(1-math.cos(angle)),0},end_v,math.pi/2-angle)))
assert(#curve==25)
local delta={0,0,0}
for _,row in ipairs(curve) do
    local map=GSA.science.rotate(row.body_to_map_xyzw,row.ideal_specific_force_body_mps2)
    delta=GSA.science.add(delta,GSA.science.scale(GSA.science.sub(map,{0,0,9.80665}),row.dt_s))
end
for axis=1,3 do near(delta[axis],end_v[axis]-start_v[axis]) end
print('GSA_MTA_BUS_BOUNDED_VIRTUAL_TRUTH_PASS 14')
