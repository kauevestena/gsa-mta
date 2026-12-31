local r=assert(arg[1])
local f=assert(io.open(r..'/meta.xml','rb'));local xml=f:read('*a');f:close()
local wanted={codec=true,authorized_thumbnail=true,bus_photo_office_selection=true,bus_photo_office_product=true,
 bus_photo_privacy=true,bus_derived_photo_format=true,bus_derived_product_stage=true}
for n in xml:gmatch('src="core/([%w_]+)%.lua"') do
 if wanted[n] then dofile(r..'/core/'..n..'.lua');wanted[n]=nil end
end
assert(next(wanted)==nil)
local J,M=GSA.codec,GSA.bus_derived_product_stage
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
 local discarded,sealed,ticks=0,0,0
 local receipt
 local token={}
 local active=true
 local sink={begin=function()return token end,
 append=function(t,i,row)assert(t==token and i==#rows+1);rows[i]=J.decode(J.encode(row),true)
  if fault=='stale-write' then active=false end
  return fault~='false-ack'
 end,
 read=function(t,i)assert(t==token);local row=rows[i]
  if fault=='corrupt' then return {id=row.id,bytes=row.bytes..' ',sha256=hash(row.bytes..' ')} end
  return row
 end,
 discard=function(t)assert(t==token);discarded=discarded+1;rows={};return true end,
 seal=function(t,bytes,sha)assert(t==token);sealed=sealed+1
  if fault=='stale-seal' then active=false end
  receipt={bytes=fault=='bad-seal' and bytes..' ' or bytes,sha256=sha};return true
 end,read_manifest=function(t)assert(t==token);return receipt end}
 local before=J.encode(source)
 M.start(source,hash,function(fn)q[#q+1]=fn;assert(#q==1)end,function()return active end,sink,
 function(ok,result)assert(#out==0);out={ok,result}end)
 while #q>0 do ticks=ticks+1;local f=table.remove(q,1);f();f();assert(ticks<8)end
 assert(#out==2 and J.encode(source)==before)
 return out,rows,discarded,sealed,ticks
end
local a,rows,discards,seals,ticks=run()
assert(a[1] and #rows==2 and discards==0 and seals==1 and ticks==3)
assert(a[2].manifest.sample_records[1].sample_id=='b' and J.decode(rows[1].bytes).quality_pass==false)
assert(a[2].manifest.sample_records[1].sha256==rows[1].sha256 and not a[2].manifest.sample_records[1].bytes)
for _,fault in ipairs({'stale-write','false-ack','corrupt','stale-seal','bad-seal'}) do
 local z,clean,d=run(fault);assert(not z[1] and #clean==0 and d==1)
end
source.privacy_masks_applied=false
local pending,clean,d,s=run();assert(not pending[1] and #clean==0 and d==1 and s==0)
source.privacy_masks_applied=true;source.prune_rejected=true
local pruned,p=run();assert(pruned[1] and #p==1 and pruned[2].manifest.sample_records[1].sample_id=='a')
print('GSA_MTA_BUS_DERIVED_PRODUCT_STAGE_PASS 8')
