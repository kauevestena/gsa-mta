-- End-to-end witness of the prepared raw stream and independent account marker.
-- The store below is an asynchronous API double, not native MTA SQLite.
local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_chunk_decoder','rain_read_batch','rain_async_transfer','rain_recorded_intake',
 'rain_recipe','rain_office_density','rain_recipe_stream','rain_office_panels','rain_quality_stream','rain_office_closeout','rain_cumulative_office'}) do
 dofile(root..'/core/'..n..'.lua')
end
dofile(root..'/server/rain_protection.lua')
dofile(root..'/server/rain_office_read.lua')
local J,B,T,P,R=GSA.codec,GSA.rain_pending_buffer,GSA.rain_async_transfer,GSA.rain_protection,GSA.rain_read_batch
local player,account={},{}
local values={}
function isElement(p) return p==player end
function getElementType(p) assert(p==player);return 'player' end
function getPlayerAccount(p) assert(p==player);return account end
function isGuestAccount(a) return false end
function getAccountName(a) assert(a==account);return 'career-a' end
function getAccountData(a,k) assert(a==account);return values[k] or false end
function setAccountData(a,k,v) assert(a==account);values[k]=v;return true end
function hash(kind,data)
 assert(kind=='sha256')
 local n=0
 for i=1,#data do n=(n*31+data:byte(i))%2147483647 end
 return string.rep(string.format('%08x',n),8)
end
local function sha(bytes) return hash('sha256',bytes) end
local assignment,id='active-rain','offload-a'
local current={id=assignment,contract='HIST-08',state='collecting',expired=false}
local function active(p,a) assert(p==player and a==account);return current end
local function eligible(a) return a==assignment and current.id==a and not current.expired end
local queue={}
local function schedule(fn) queue[#queue+1]=fn end
local function drain()
 local steps=0
 while #queue>0 do
  local fn=table.remove(queue,1);fn();steps=steps+1;assert(steps<10000)
 end
end
local chunks,durable={},nil
local store={}
function store.stage(batch,c,done)
 assert(batch==id and chunks[c.ordinal]==nil)
 chunks[c.ordinal]=c.bytes
 schedule(function() done(true) end)
end
function store.commit(receipt,t,valid,done)
 assert(valid())
 receipt.saved_at=t;durable=receipt
 schedule(function() done(true,durable) end)
end
function store.read(batch,done)
 assert(batch==id);schedule(function() done(true,durable) end)
end
function store.read_chunk(receipt,i,done)
 assert(receipt==durable)
 schedule(function() done(true,chunks[i]) end)
end
local function bind(career,a)
 assert(career=='career-a' and a==assignment);return store
end
local mark,open,owns=P.bind(player,bind,active)
local buf=B.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=false}
local resources={protected_returns=0,free_units=3,remaining_autonomy_s=10,gimbalina_fled=false}
local function sample()return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}}end
for i=1,3 do
 field.rack_needs_calibration=i==2
 assert(buf:capture(115+i,field,.2,0,resources,sample)~=nil)
end
local count=buf.counts();local snapshot=J.encode(buf.snapshot())
local receipt
T.start(buf,store,sha,assignment,id,22*3600,schedule,eligible,mark,function(ok,x) assert(ok);receipt=x end)
drain()
assert(receipt and receipt.return_count==count and buf.counts()==0 and next(values)~=nil)
local got
R.start(open,assignment,id,schedule,owns,function(ok,x) assert(ok);got=x end)
drain()
assert(got and got.return_count==count and J.encode(got.slices)==snapshot)
local Office=GSA.rain_office_read
local snapshot_request={owner=account,assignment_id=assignment,revision='rev-a',
 protected_ids={{id='not-an-active-receipt',registered_at_s=1}}}
current.office_revision='rev-a'
current.protected_lidar_batches={{id=id,registered_at_s=100}}
local function intake(request)
 local replies={}
 Office.start(player,bind,active,request,schedule,function(ok,value) replies[#replies+1]={ok,value} end)
 return replies
end
local out=intake(snapshot_request)
drain()
assert(#out==1 and out[1][1] and out[1][2].batch_ids[1]==id)
assert(#out[1][2].points>0 and #out[1][2].source_passes==#out[1][2].points)
for _,pass in ipairs(out[1][2].source_passes) do assert(pass==0) end
local expected={}
for _,row in ipairs(got.slices) do
 if not row.rack_needs_calibration then
  local s=row.recorded
  for _,p in ipairs(GSA.tunnel_slice.project_returns(s,GSA.rain_range_replay.solve(s.rain_ranges,s.time_s))) do
   expected[#expected+1]={id=p.id,position_enu_m={p.east,p.north,p.up},intensity=p.intensity,time_s=p.time_s,number=p.number}
  end
 end
end
assert(J.encode(out[1][2].points)==J.encode(expected))

local function review()
 local replies={}
 Office.review_full(player,bind,active,snapshot_request,schedule,function(ok,value)
  assert(#replies==0);replies[1]={ok,value}
 end)
 return replies
end
local Recipe,Quality=GSA.rain_recipe_stream,GSA.rain_quality_stream
for _,filter in ipairs({false,true}) do
 current.filter_selected=filter
 local reply=review();drain()
 assert(#reply==1 and reply[1][1],tostring(reply[1] and reply[1][2]))
 local r=reply[1][2];local recipe=filter and 'filtered' or 'unfiltered'
 assert(r.recipe==recipe and r.eligible_raw_returns==#expected)
 local direct=assert(GSA.rain_cumulative_office.review_prepared(expected,1,recipe))
 assert(J.encode(r.report)==J.encode(direct))
 assert(J.encode(r.source_passes)==J.encode(out[1][2].source_passes))
 assert(r.batch_ids[1]==id and not r.report.closeout.passed and r.report.closeout.report_available)
end
local key=assert(next(values));local saved=values[key]
local raw_before=table.concat(chunks)
local original_recipe,original_quality=Recipe.start,Quality.start
local denied=0
local function scenario(stage,change,restore)
 local called=false
 local function sabotage(fn)
  return function(...)
   called=true
   fn(...)
   -- Each stage queues work before returning. This mutation happens after
   -- verified intake or after recipe completion, before the next tick.
   change()
  end
 end
 if stage=='recipe' then Recipe.start=sabotage(original_recipe)
 else Quality.start=sabotage(original_quality) end
 current.filter_selected=true
 local reply=review();drain()
 assert(called and #reply==1 and not reply[1][1] and type(reply[1][2])=='string')
 restore();Recipe.start,Quality.start=original_recipe,original_quality
 denied=denied+1
end
for _,stage in ipairs({'recipe','quality'}) do
 scenario(stage,function() values[key]=nil end,function() values[key]=saved end)
 scenario(stage,function() current.filter_selected=false end,function() current.filter_selected=true end)
 scenario(stage,function() current.office_revision='rev-b' end,function() current.office_revision='rev-a' end)
 local saved_account=getPlayerAccount
 scenario(stage,function() getPlayerAccount=function()return nil end end,
  function() getPlayerAccount=saved_account end)
 scenario(stage,function() current.expired=true end,function() current.expired=false end)
 scenario(stage,function() current.protected_lidar_batches[1].registered_at_s=99 end,
  function() current.protected_lidar_batches[1].registered_at_s=100 end)
end
assert(table.concat(chunks)==raw_before and values[key]==saved and J.encode(got.slices)==snapshot)
local good=review();drain();assert(#good==1 and good[1][1])

-- The same real writer/decoder/projection path exceeds the prepared cap.
-- No new custody receipt, raw byte, or mission state is made by review.
id='offload-b';chunks={};durable=nil
local large=B.new()
field.rack_needs_calibration=false
resources.free_units=16
for i=1,60 do assert(large:capture(300+i,field,.2,0,resources,sample)~=nil) end
local large_count=large.counts()
assert(large_count>7200 and large_count<160000)
local new_receipt
T.start(large,store,sha,assignment,id,22*3600,schedule,eligible,mark,
 function(ok,x)assert(ok);new_receipt=x end)
drain()
assert(new_receipt and new_receipt.return_count==large_count and large.counts()==0)
current.office_revision='rev-b'
snapshot_request.revision='rev-b'
current.protected_lidar_batches={{id=id,registered_at_s=101}}
current.filter_selected=false
local prepared={}
Office.review(player,bind,active,snapshot_request,schedule,function(ok,v)prepared={ok,v}end)
drain();assert(not prepared[1] and prepared[2]=='office_return_limit')
local before_large=table.concat(chunks)
local full=review();drain()
assert(#full==1 and full[1][1])
local result=full[1][2]
assert(result.eligible_raw_returns==large_count and #result.report.retained_ids==large_count and result.recipe=='unfiltered')
assert(result.report.closeout.report_available and not result.report.closeout.passed)
assert(current.state=='collecting' and table.concat(chunks)==before_large)

current.filter_selected=true
local filtered=review();drain()
assert(#filtered==1 and filtered[1][1])
local f=filtered[1][2]
assert(f.eligible_raw_returns==large_count and f.recipe=='filtered' and f.report.closeout.report_available)
assert(#f.report.retained_ids<=large_count and #f.report.derived_ids<=#f.report.retained_ids)
assert(current.state=='collecting' and table.concat(chunks)==before_large)

-- Native FIFO wrapper: test the cancellation contract without native MTA.
local cancelled,closed
GSA.viaduct_office_read={native_schedule=function(on_failure)
 cancelled=on_failure;closed=false
 return function(fn) if not closed then schedule(function()if not closed then fn()end end) end end,
 function() closed=true end
end}
local native={}
Office.review_full_native(player,bind,active,snapshot_request,function(ok,value)
 assert(#native==0);native[1]={ok,value}
end)
cancelled('queue_closed')
drain()
assert(closed and #native==1 and not native[1][1] and native[1][2]=='queue_closed')
local native_ok={}
Office.review_full_native(player,bind,active,snapshot_request,function(ok,value)
 assert(#native_ok==0);native_ok[1]={ok,value}
end)
drain()
assert(closed and #native_ok==1 and native_ok[1][1] and J.encode(native_ok[1][2].report)==J.encode(f.report))
print('GSA_MTA_RAIN_FULL_OFFICE_REVIEW_PASS',#expected,denied,large_count)

