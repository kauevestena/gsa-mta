-- Detached original pickup configuration and unobstructed traction step.
local P={}
GSA.originalPickupRig=P
local mounts={
 {'slot_gnss_primary',8,450},{'slot_gnss_secondary',8,450},{'slot_imu_core',10,550},
 {'slot_wheel_dmi',6,380},{'slot_computer',110,4200},{'slot_storage',22,1500},
 {'slot_power',40,11000},{'slot_roof_cam_a',20,950},{'slot_lidar_a',16,4100},{'slot_lidar_b',16,4100}
}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end
function P.configure(level)
 if not finite(level) or level%1~=0 or level<0 then return nil end
 local ok=level>=5
 local count,watts,grams=0,0,0;local lidar={}
 if ok then
  for _,m in ipairs(mounts) do
   count=count+1;watts=watts+m[2];grams=grams+m[3]
   if m[1]:sub(1,11)=='slot_lidar_' then lidar[#lidar+1]=m[1] end
  end
 end
 return {level=level,expected_success=ok,reason=ok and 'pickup.rig.ready' or 'pickup.error.platform_requires_level_5',
  mount_count=count,power_w=watts,weight_g=grams,lidar_slots=lidar,dual_heading=ok,wheel_dmi=ok}
end
function P.step(r)
 if type(r)~='table' or type(r.four_wheel_drive)~='boolean' then return nil end
 for _,k in ipairs({'initial_speed_mps','dt_s','slope_rad','surface_grip','throttle'}) do
  if not finite(r[k]) then return nil end
 end
 if r.initial_speed_mps<0 or r.initial_speed_mps>20 or r.dt_s<=0 or r.surface_grip<=0 then return nil end
 local throttle=clamp(r.throttle,0,1)
 local effective=r.surface_grip*(r.four_wheel_drive and 1.65 or .48)
 local maxAccel=6*effective
 local slope=math.sin(r.slope_rad)
 local resistance=9.81*slope
 local request=throttle*6*(.4+.6*math.min(1.2,r.surface_grip))
 local slip=clamp(1-math.min(1,effective/math.max(.25,1+math.abs(slope)*2.5)),.01,.95)
 local stalled=maxAccel<1.02*resistance
 local acceleration=stalled and -(resistance-maxAccel) or math.min(request,maxAccel)-resistance*.45-r.initial_speed_mps*.14
 local cap=20*clamp(r.surface_grip*(r.four_wheel_drive and 1.05 or .85),.35,1)
 local nextSpeed=clamp(r.initial_speed_mps+acceleration*r.dt_s,0,cap)
 return {speed_mps=nextSpeed,distance_m=nextSpeed*r.dt_s,slip_ratio=slip,stalled=stalled and nextSpeed<=.05,
  autonomy_debit_s=r.dt_s*(throttle>0 and 1 or .25)}
end
