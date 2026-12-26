-- Original detached fixed Kombi resource reference. Never live tunnel acceptance.
local K={};GSA.originalKombiRig=K
local mounts={{'slot_gnss_primary',8,450},{'slot_imu_core',10,550},{'slot_computer',105,4000},
 {'slot_storage',20,1400},{'slot_power',35,10500},{'slot_lidar_a',10,4200},
 {'slot_wheel_dmi',6,380},{'slot_cam_360',38,1900}}
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function whole(n) return finite(n) and n%1==0 end
function K.units(returns)
 if not whole(returns) or returns<0 or returns>1e12 then return nil end
 return math.ceil(returns/1000)
end
function K.configure(r)
 if type(r)~='table' or not whole(r.player_level) or r.player_level<0 or not whole(r.lidar_grade) or r.lidar_grade<4 or r.lidar_grade>6
  or type(r.include_dmi)~='boolean' or type(r.include_dual)~='boolean' or type(r.include_panorama)~='boolean' then return nil end
 local reason='kombi.rig.configured'
 if r.player_level<r.lidar_grade or r.lidar_grade>4 then
  reason=('kombi.error.lidar_l%d_requires_level_%d'):format(r.lidar_grade,r.lidar_grade)
 elseif r.include_dual then reason='kombi.error.dual_antenna_requires_level_5' end
 local ok=reason=='kombi.rig.configured'
 local count,watts,grams=0,0,0
 if ok then
  for _,m in ipairs(mounts) do
   if (r.include_dmi or m[1]~='slot_wheel_dmi') and (r.include_panorama or m[1]~='slot_cam_360') then
    count=count+1;watts=watts+m[2];grams=grams+m[3]
   end
  end
 end
 return {success=ok,reason=reason,mount_count=count,power_w=watts,weight_g=grams,wheel_dmi=ok and r.include_dmi,
  dual_heading=false,supports_ppk=ok,capabilities=ok and {'lidar_l4','dmi','imu_tatica','ppk'} or {}}
end
local function ties_even(v)
 local l=math.floor(v);local f=v-l
 if f>.5 or (f==.5 and l%2~=0) then return l+1 end
 return l
end
function K.replay(r)
 if type(r)~='table' or type(r.segments)~='table' or #r.segments==0 or #r.segments>1024
  or not finite(r.returns_per_s) or r.returns_per_s<0 or not finite(r.unload_stop_s) or r.unload_stop_s<0
  or type(r.unload_after_indices)~='table' then return nil end
 local unload={}
 for _,i in ipairs(r.unload_after_indices) do
  if not whole(i) or i<0 or i>=#r.segments then return nil end
  unload[i]=true
 end
 local distance,elapsed,blackout,total,pending,peak=0,0,0,0,0,0
 local ids={};local reason='kombi.corridor.completed'
 for i,s in ipairs(r.segments) do
  if type(s)~='table' or type(s.id)~='string' or not s.id:find('%S') or not finite(s.length_m) or s.length_m<=0
   or not finite(s.speed_mps) or s.speed_mps<=0 or not whole(s.passes) or s.passes<=0 or type(s.blackout)~='boolean' then return nil end
  if s.speed_mps>16+1e-6 then reason='kombi.error.segment_speed_exceeds_platform_limit';break end
  local dist=s.length_m*s.passes;local dt=dist/s.speed_mps
  local product=dt*r.returns_per_s
  if not finite(product) or product>1e12 or not finite(dt) or not finite(dist) then return nil end
  local returns=ties_even(product)
  distance=distance+dist;elapsed=elapsed+dt
  if s.blackout then blackout=blackout+dt end
  total=total+returns;pending=pending+returns
  if not K.units(pending) then return nil end
  peak=math.max(peak,K.units(pending))
  if K.units(pending)>4000 then reason='kombi.error.storage_capacity_exceeded';break end
  if elapsed>3600+1e-9 then reason='kombi.error.autonomy_exhausted';break end
  if unload[i-1] then
   elapsed=elapsed+r.unload_stop_s
   if elapsed>3600+1e-9 then reason='kombi.error.autonomy_exhausted';break end
   pending=0;ids[#ids+1]=s.id
  end
 end
 return {success=reason=='kombi.corridor.completed',reason=reason,distance_m=distance,elapsed_s=elapsed,
  remaining_autonomy_s=math.max(0,3600-elapsed),total_returns=total,peak_storage=peak,pending_storage=K.units(pending),
  blackout_s=blackout,autonomy_ok=elapsed<=3600+1e-9,storage_ok=peak<=4000,unload_after_ids=ids}
end
