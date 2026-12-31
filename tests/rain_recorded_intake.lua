local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_chunk_decoder','rain_read_batch','rain_recorded_intake'}) do
 dofile(root..'/core/'..n..'.lua')
end
local J,C,B,O,Slice,Ranges=GSA.codec,GSA.rain_chunks,GSA.rain_pending_buffer,GSA.rain_recorded_intake,GSA.tunnel_slice,GSA.rain_range_replay
local assignment='rain-assignment'
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=false}
local resources={protected_returns=0,free_units=6,remaining_autonomy_s=10,gimbalina_fled=false}
local function sample()return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}}end
local function hash(_)return string.rep('a',64)end
local function batch(id,offset,uncalibrated)
 local b=B.new()
 for i=1,3 do
  field.rack_needs_calibration=uncalibrated or i==2
  assert(b:capture(offset+i,field,.2,0,resources,sample)~=nil)
 end
 local snapshot=b.snapshot()
 local writer=assert(C.prepare(assert(b:lease_pending(id)),assignment,hash,1024))
 local parts={}
 while true do
  local e,r=writer.step(128)
  if e=='chunk' then parts[#parts+1]=r.bytes
  elseif e~='progress' then assert(e=='complete');break end
 end
 return {parts=parts,snapshot=snapshot}
end
local sources={a=batch('a',115),b=batch('b',230)}
local expected,passes={},{}
for k,id in ipairs({'a','b'}) do
 for _,row in ipairs(sources[id].snapshot) do
  if not row.rack_needs_calibration then
   local s=row.recorded
   for _,p in ipairs(Slice.project_returns(s,Ranges.solve(s.rain_ranges,s.time_s))) do
    expected[#expected+1]={id=p.id,position_enu_m={p.east,p.north,p.up},intensity=p.intensity,time_s=p.time_s,number=p.number}
    passes[#passes+1]=k-1
   end
  end
 end
end
local function run(opts)
 opts=opts or {}
 local queue,alive,opened,results={}, {a=true,b=true}, {}, {}
 for id in pairs(sources) do alive[id]=true end
 local function schedule(fn)queue[#queue+1]=fn end
 local function current(a)return a==assignment and not opts.changed end
 local function open(a,id,done)
  assert(a==assignment and sources[id])
  opened[#opened+1]=id
  if opts.revoke and id=='b' then alive.a=false end
  local at=1
  local stream={
   is_current=function()return alive[id] end,
   read_next=function(cb)
    local part=sources[id].parts[at];at=at+1
    schedule(function()cb(true,part)end)
   end
  }
  schedule(function()done(stream);done(stream)end)
 end
 local selected=opts.selected or {{id='b',registered_at_s=17},{id='a',registered_at_s=17}}
 O.start(open,assignment,selected,schedule,current,function(ok,r)results[#results+1]={ok,r}end)
 if opts.mutate then selected[1].id='missing';selected[2].registered_at_s=0 end
 local ticks=0
 while #queue>0 do
  local fn=table.remove(queue,1);fn();ticks=ticks+1
  assert(ticks<10000 and #results<=1)
  if opts.change_after and #opened>0 then opts.changed=true end
 end
 assert(#results==1)
 return results[1],opened,ticks
end
local good,opened,ticks=run()
assert(good[1] and table.concat(opened,',')=='a,b' and ticks>20)
assert(J.encode(good[2].points)==J.encode(expected))
assert(J.encode(good[2].source_passes)==J.encode(passes))
assert(good[2].eligible_raw_returns==#expected and table.concat(good[2].batch_ids,',')=='a,b')
local detached=run({mutate=true})
assert(detached[1] and J.encode(detached[2].points)==J.encode(expected))
assert(not run({revoke=true})[1])
assert(not run({change_after=true})[1])
assert(not run({selected={{id='a',registered_at_s=1},{id='a',registered_at_s=2}}})[1])
local many={}
for i=1,24 do
 local id='bulk'..i
 sources[id]=batch(id,400+i*4)
 many[#many+1]={id=id,registered_at_s=i}
end
local too_many=run({selected=many})
assert(not too_many[1] and too_many[2]=='office_return_limit')
local empty=run({selected={}})
assert(not empty[1] and empty[2]=='invalid_office_selection')
sources.uncalibrated=batch('uncalibrated',700,true)
local none=run({selected={{id='uncalibrated',registered_at_s=1}}})
assert(none[1] and #none[2].points==0 and table.concat(none[2].batch_ids,',')=='uncalibrated')
local preserved=run({selected={{id='a',registered_at_s=2},{id='uncalibrated',registered_at_s=1}}})
assert(preserved[1] and table.concat(preserved[2].batch_ids,',')=='uncalibrated,a')
assert(#preserved[2].points==#expected/2)
for i,pass in ipairs(preserved[2].source_passes) do
 assert(pass==1 and J.encode(preserved[2].points[i])==J.encode(expected[i]))
end
print('GSA_MTA_RAIN_RECORDED_INTAKE_PASS',#expected,ticks)
