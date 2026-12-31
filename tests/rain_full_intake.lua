local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_chunk_decoder','rain_read_batch','rain_recorded_intake'}) do
 dofile(root..'/core/'..n..'.lua')
end
local C,B,O,Slice,Ranges=GSA.rain_chunks,GSA.rain_pending_buffer,GSA.rain_recorded_intake,GSA.tunnel_slice,GSA.rain_range_replay
local assignment='full-rain'
local b=B.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=false}
assert(b:capture(116,field,.2,0,{protected_returns=0,free_units=6,remaining_autonomy_s=10,gimbalina_fled=false},
 function() return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}} end))
local row=b.snapshot()[1]
local measurement=row.recorded.returns[1]
local function batch(id,n,offset,uncalibrated)
 local slices=math.ceil(n/1000)
 local writer=assert(C.prepare({id=id,return_count=n,slice_count=slices,storage_units=math.ceil(n/1000),
 current=function()return true end,
 read_slice=function(i)
  local s=GSA.codec.decode(GSA.codec.encode(row))
  local r=s.recorded
  r.tick=offset+i
  r.time_s=r.tick/60
  r.rain_ranges=assert(Ranges.observe(field.enu_m,.2,r.tick))
  s.rack_needs_calibration=uncalibrated
  r.rack_calibrated=not uncalibrated
  r.returns={}
  for j=1,math.min(1000,n-(i-1)*1000) do r.returns[j]=measurement end
  return s
 end},assignment,function()return string.rep('a',64)end))
 local parts={}
 while true do
  local event,item=writer.step(256)
  if event=='chunk' then parts[#parts+1]=item.bytes
  elseif event~='progress' then assert(event=='complete',event);break end
 end
 return parts
end
local parts={}
for i=1,4 do parts['b'..i]=batch('b'..i,40000,1000*i,i==2) end
parts.extra=batch('extra',1,5000,false)
local function run(full,extra,revoke)
 local queue,answer,selected,alive={},{},{},true
 for i=4,1,-1 do selected[#selected+1]={id='b'..i,registered_at_s=i} end
 if extra then selected[#selected+1]={id='extra',registered_at_s=5} end
 local function schedule(fn) queue[#queue+1]=fn end
 local function open(a,id,done)
  assert(a==assignment)
  local at=1
  if revoke and id=='b2' then alive=false end
  done({is_current=function()return alive end,read_next=function(cb)
   local chunk=parts[id][at];at=at+1
   schedule(function()cb(true,chunk)end)
  end})
 end
 local start=full and O.start_full or O.start
 start(open,assignment,selected,schedule,function(a)return a==assignment end,
  function(ok,value) assert(#answer==0);answer={ok,value} end)
 local ticks=0
 while #queue>0 do local f=table.remove(queue,1);f();ticks=ticks+1;assert(ticks<200000) end
 assert(#answer==2)
 return answer,ticks
end
local good,ticks=run(true,false,false)
assert(good[1],tostring(good[2]))
assert(good[2].eligible_raw_returns==120000 and #good[2].points==120000 and #good[2].source_passes==120000)
assert(table.concat(good[2].batch_ids,',')=='b1,b2,b3,b4')
local previous,expected
for i,p in ipairs(good[2].points) do
 local pass=good[2].source_passes[i]
 local offset=(i-1)%40000
 local tick=(pass+1)*1000+math.floor(offset/1000)+1
 assert(pass==(i<=40000 and 0 or i<=80000 and 2 or 3) and p.intensity==measurement.intensity)
 assert(p.id==tick*1024+offset%1000 and p.time_s==tick/60)
 if previous~=tick then
  previous=tick
  local r={mount=row.recorded.mount,tick=tick,time_s=tick/60,returns={measurement}}
  expected=Slice.project_returns(r,Ranges.solve(assert(Ranges.observe(field.enu_m,.2,tick)),r.time_s))[1]
 end
 assert(p.position_enu_m[1]==expected.east and p.position_enu_m[2]==expected.north and p.position_enu_m[3]==expected.up)
end
good=nil;collectgarbage()
local over=run(true,true,false);assert(not over[1] and over[2]=='office_return_limit')
local prepared=run(false,false,false);assert(not prepared[1] and prepared[2]=='office_return_limit')
local stale=run(true,false,true);assert(not stale[1])
print('GSA_MTA_RAIN_FULL_INTAKE_PASS',120000,160000,ticks)
