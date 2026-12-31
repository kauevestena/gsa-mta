local r=assert(arg[1])
local f=assert(io.open(r..'/meta.xml','rb'));local xml=f:read('*a');f:close()
local wanted={codec=true,authorized_thumbnail=true,bus_photo_office_selection=true,bus_photo_office_product=true,
 bus_photo_privacy=true,bus_derived_photo_format=true,bus_derived_product_stage=true,bus_derived_product_async=true}
for n in xml:gmatch('src="core/([%w_]+)%.lua"') do
 if wanted[n] then dofile(r..'/core/'..n..'.lua');wanted[n]=nil end
end
assert(next(wanted)==nil)
local J,M=GSA.codec,GSA.bus_derived_product_async
local function hash(s)
 local v=0;for i=1,#s do v=(v*31+s:byte(i))%2147483647 end
 return string.rep(string.format('%08x',v),8)
end
local function photo(id,quality,sens)
 return {sample_id=id,sensor_id='camera-360-left',timestamp_s=36000,quality_pass=quality,
 observed_features=sens and {{target_id='sensitive',requires_privacy_review=true,bounds_px={4,5,30,40}}} or {},privacy_masks={},
 camera_packet={intrinsics={width=512,height=512},thumbnail={width=256,height=144,format='rgb8',full_texture_persisted=false},
 thumbnail_rgb_base64=string.rep('////',256*144)}}
end
local function batch(id,registered,start,photos)
 return {batch_id=id,registered_at_s=registered,start_time_s=start,stage='Protected',contract_id='HIST-05',
 manifest_member=true,machine_protected=true,samples=photos}
end
local source={contract_id='HIST-05',prune_rejected=false,mode='Technical',privacy_masks_applied=true,
 artifacts={batch('late',10,30,{photo('a',true,true)}),batch('early',20,10,{photo('b',false,true)})}}

local function run(fault)
 local q,out,rows={}, {}, {}
 local discarded,sealed,ticks,began=0,0,0,0
 local receipt
 local token='stage1'
 local active=true
 local function enqueue(fn)q[#q+1]=fn;assert(#q==1)end
 local function callback(fn,...)local a={...};enqueue(function()fn((table.unpack or unpack)(a));fn((table.unpack or unpack)(a))end)end
 local sink={begin=function(t,done)
  assert(t==token);began=began+1
  if fault=='stale-begin' then active=false end
  callback(done,fault~='collision')
 end,
 append=function(t,i,row,done)assert(t==token and i==#rows+1);rows[i]=J.decode(J.encode(row),true)
  if fault=='stale-write' then active=false end
  if fault=='throw-write' then error('write threw') end
  callback(done,fault~='false-ack')
 end,
 read=function(t,i,done)assert(t==token);local row=rows[i]
  if fault=='stale-read' then active=false end
  if fault=='corrupt' then row={id=row.id,bytes=row.bytes..' ',sha256=hash(row.bytes..' ')} end
  callback(done,true,row)
 end,
 discard=function(t,done)assert(t==token);discarded=discarded+1;rows={};callback(done,fault~='cleanup-failure') end,
 seal=function(t,bytes,sha,n,done)assert(t==token and n==#rows);sealed=sealed+1
  if fault=='stale-seal' then active=false end
  receipt={bytes=fault=='bad-seal' and bytes..' ' or bytes,sha256=sha};callback(done,true)
 end,
 read_manifest=function(t,done)assert(t==token);if fault=='stale-manifest-read' then active=false end;callback(done,true,receipt) end}
 local before=J.encode(source)
 M.start(source,hash,function(fn)
  if fault=='schedule-failure' then error('schedule rejected') end
  enqueue(function()fn();fn()end)
 end,function()return active end,sink,token,function(ok,value)assert(#out==0);out={ok,value}end)
 while #q>0 do ticks=ticks+1;table.remove(q,1)();assert(ticks<30)end
 assert(#out==2 and J.encode(source)==before and began==1)
 return out,rows,discarded,sealed,ticks
end
local a,rows,d,s=run()
assert(a[1] and #rows==2 and d==0 and s==1)
assert(a[2].manifest.sample_records[1].sample_id=='b' and J.decode(rows[1].bytes).quality_pass==false)
assert(a[2].manifest.sample_records[1].sha256==rows[1].sha256 and not a[2].manifest.sample_records[1].bytes)
-- Match the independent synchronous stage's complete manifest and records.
local sr,sm,so={},nil,nil
local sync={begin=function()return 'sync' end,
 append=function(_,i,row)sr[i]=row;return true end,
 read=function(_,i)return sr[i]end,
 discard=function()error('unexpected discard')end,
 seal=function(_,bytes,sha)sm={bytes=bytes,sha256=sha};return true end,
 read_manifest=function()return sm end}
local sq={}
GSA.bus_derived_product_stage.start(source,hash,function(fn)sq[#sq+1]=fn end,function()return true end,sync,
 function(ok,result)assert(ok);so=result end)
while #sq>0 do table.remove(sq,1)()end
assert(J.encode(a[2].manifest)==J.encode(so.manifest) and a[2].manifest_sha256==so.manifest_sha256)
assert(J.encode(rows)==J.encode(sr))
for _,fault in ipairs({'stale-begin','stale-write','stale-read','stale-manifest-read','false-ack','throw-write','corrupt','stale-seal','bad-seal','schedule-failure'}) do
 local z,clean,n=run(fault);assert(not z[1] and #clean==0 and n==1,fault)
end
local collision,_,discard=run('collision');assert(not collision[1] and collision[2]=='stage_unavailable' and discard==0)
source.privacy_masks_applied=false
local pending,clean,n,seals=run();assert(not pending[1] and #clean==0 and n==1 and seals==0)
local failed=run('cleanup-failure');assert(not failed[1] and failed[2]=='staged_derivative_cleanup_failed')
source.privacy_masks_applied=true;source.prune_rejected=true
local pruned,p=run();assert(pruned[1] and #p==1 and pruned[2].manifest.sample_records[1].sample_id=='a')
print('GSA_MTA_BUS_DERIVED_PRODUCT_ASYNC_PASS 16')
