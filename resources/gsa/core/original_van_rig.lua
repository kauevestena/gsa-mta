-- Original detached engineering van model. Not a purchase, live rig or capture.
local V={}
GSA.originalVanRig=V
local mounts={
 {'slot_gnss_primary',8,450},{'slot_gnss_secondary',8,450},{'slot_imu_core',10,550},
 {'slot_wheel_dmi',6,380},{'slot_computer',120,4500},{'slot_storage',25,1500},
 {'slot_power',80,12000},{'slot_cam_360',40,2100},{'slot_pavement_cam_a',30,1400},
 {'slot_pavement_cam_b',30,1400},{'slot_lidar_a',24,4300},{'slot_lidar_b',24,4300}
}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function whole(x) return finite(x) and x%1==0 end
function V.mascot()
 return {retired_dashboard_mascot=true,injured=false,stress=0,feeds_stabilization_error=false,
    bobble_visual_only=true,note_key='mascot.gimbalina.van_retired_happy'}
end
function V.configure(level)
 if not whole(level) or level<0 then return nil end
 local ok=level>=6
 local watts,grams,count=0,0,0
 local lidar,pavement={},{}
 if ok then
  for _,row in ipairs(mounts) do
   count=count+1;watts=watts+row[2];grams=grams+row[3]
   if row[1]:sub(1,11)=='slot_lidar_' then lidar[#lidar+1]=row[1] end
   if row[1]:sub(1,18)=='slot_pavement_cam_' then pavement[#pavement+1]=row[1] end
  end
 end
 return {level=level,expected_success=ok,reason=ok and 'van.rig.configured' or 'van.error.platform_requires_level_6',
    mount_count=count,power_w=watts,weight_g=grams,lidar_slots=lidar,pavement_slots=pavement,
    panoramic=ok,dual_heading=ok,wheel_dmi=ok}
end
function V.fleet(owned)
 if type(owned)~='table' then return nil end
 local set={}
 for _,id in ipairs(owned) do set[id]=true end
 for _,id in ipairs({'handcart','bicycle','scooter','car','kombi','pickup','van'}) do
  if not set[id] then return false end
 end
 return true
end
local function rounded(v)
 local scaled=v*1000
 local floor=math.floor(scaled)
 local fraction=scaled-floor
 if fraction>.5 or (fraction==.5 and floor%2~=0) then floor=floor+1 end
 return floor/1000
end
function V.replay(row)
 if type(row)~='table' or not finite(row.distance_m) or row.distance_m<=0
  or not finite(row.target_speed_mps) or row.target_speed_mps<=0
  or not whole(row.storage_per_s) or row.storage_per_s<0 or row.storage_per_s>1e9
  or not whole(row.initial_used_storage) or row.initial_used_storage<0 or row.initial_used_storage>16000
  or not finite(row.initial_used_autonomy_s) or row.initial_used_autonomy_s<0 or row.initial_used_autonomy_s>5400 then return nil end
 local speed=math.min(row.target_speed_mps,18)
 local remainder=row.distance_m
 local distance,elapsed=0,0
 local autonomy=math.max(0,5400-row.initial_used_autonomy_s)
 local used=row.initial_used_storage
 local reason=GSA.codec.null
 -- No more than 10,801 iterations with positive capped physical autonomy.
 for _=1,10802 do
  if remainder<=1e-6 then break end
  if autonomy<=0 then reason='van.capture_stopped.autonomy_exhausted';break end
  if used>=16000 then reason='van.capture_stopped.virtual_storage_full';break end
  local step=math.min(.5,remainder/speed,autonomy)
  local cost=math.ceil(row.storage_per_s*step)
  if used+cost>16000 then used=16000;reason='van.capture_stopped.virtual_storage_full';break end
  local travel=speed*step
  distance=distance+travel;remainder=math.max(0,remainder-travel)
  elapsed=elapsed+step;autonomy=math.max(0,autonomy-step);used=used+cost
 end
 if remainder>1e-6 and reason==GSA.codec.null then return nil end
 return {completed=reason==GSA.codec.null,reason=reason,distance_m=rounded(distance),elapsed_s=rounded(elapsed),
  peak_speed_mps=speed,consumed_storage=used,remaining_autonomy_s=rounded(autonomy)}
end
