-- Detached physical scan clock, not a live ray caster or recorder.
local L={};GSA.originalL6ScanClock=L
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function whole(n) return finite(n) and n%1==0 end
local function even(n)
 local a=math.floor(n);local rest=n-a
 return (rest>.5 or (rest==.5 and a%2~=0)) and a+1 or a
end
function L.nearest(epoch,snaps)
 if not finite(epoch) or type(snaps)~='table' then return nil end
 local best=nil;local skew=math.huge
 for _,s in ipairs(snaps) do
  if type(s)~='table' or type(s[1])~='string' or not finite(s[2]) then return nil end
  local delta=math.abs(s[2]-epoch)
  if delta<=.05+1e-9 and delta<skew then best=s[1];skew=delta end
 end
 return {selected=best or GSA.codec.null,dropped=best and 0 or 1}
end
function L.schedule(r)
 if type(r)~='table' or not whole(r.render_fps) or r.render_fps<=0 or r.render_fps>240 or not finite(r.duration_s) or r.duration_s<=0 or r.duration_s>360 or type(r.trajectory_window)~='table' or type(r.snapshots)~='table' then return nil end
 local lo,hi=r.trajectory_window[1],r.trajectory_window[2]
 if not finite(lo) or not finite(hi) or lo>hi then return nil end
 for _,s in ipairs(r.snapshots) do if type(s)~='table' or type(s[1])~='string' or not finite(s[2]) then return nil end end
 local count=even(r.duration_s*r.render_fps)
 local t,times,drops=0,{},0
 for tick=1,count do
  while t<=tick*(1/r.render_fps)+1e-9 and t<r.duration_s-1e-9 do
   if t<lo or t>hi then break end
   if #r.snapshots>0 then drops=drops+L.nearest(t,r.snapshots).dropped end
   times[#times+1]=even(t*1e6)/1e6
   t=t+1/5
  end
 end
 return {render_ticks=count,scan_times_s=times,scan_count=#times,scheduled_primary_rays=#times*3200,expired_snapshot_epochs=drops}
end
