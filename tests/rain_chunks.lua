local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks'}) do dofile(root..'/core/'..n..'.lua') end
local B,C,J=GSA.rain_pending_buffer,GSA.rain_chunks,GSA.codec
-- Deterministic test-only digest. Native caller provides actual SHA-256.
local function hash(s)
 local n=1
 for i=1,#s do n=(n*131+string.byte(s,i))%2147483647 end
 return string.rep(string.format('%08x',n),8)
end
local b=B.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=false}
local resources={protected_returns=0,free_units=3,remaining_autonomy_s=10,gimbalina_fled=false}
local function sample() return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}} end
assert(b:capture(1,field,.2,0,resources,sample)==1)
field.rack_needs_calibration=true
assert(b:capture(2,field,.2,0,resources,sample)==0)
local before=J.encode(b.snapshot())
local lease=assert(b:lease_pending('rain-upload-1'))
local function emit(l,assign,budget)
 local worker=assert(C.prepare(l,assign,hash,1024))
 assert(worker.step(0)=='invalid_budget')
 local chunks,events={},0
 while true do
  local kind,row=worker.step(budget)
  if kind=='complete' then return row,chunks,events end
  if kind=='chunk' then
   assert(row.ordinal==#chunks+1 and #row.bytes<=1024 and row.sha256==hash(row.bytes))
   chunks[#chunks+1]=row.bytes
  else assert(kind=='progress',kind);events=events+1 end
 end
end
local a,parts,events=emit(lease,'career-1',1)
assert(events>0 and #parts>1 and C.check_manifest(a,'career-1',hash))
assert(not C.check_manifest(a,'career-2',hash))
local body=J.decode(table.concat(parts))
assert(body.contract=='HIST-08' and body.assignment_id=='career-1' and body.id=='rain-upload-1')
assert(body.return_count==lease.return_count and body.storage_units==lease.storage_units)
assert(J.encode(body.slices)==before and body.slices[2].rack_needs_calibration)
assert(lease.pause())
local retry=assert(b:lease_pending('rain-upload-1'))
local r,again=emit(retry,'career-1',128)
assert(J.encode(r)==J.encode(a) and table.concat(again)==table.concat(parts))
local foreign=emit(retry,'career-2',17);assert(foreign.sha256~=a.sha256)
local tampered=J.decode(J.encode(a));tampered.manifest.chunks[1].bytes=tampered.manifest.chunks[1].bytes+1
assert(not C.check_manifest(tampered,'career-1',hash))
local broken={id=retry.id,return_count=retry.return_count,slice_count=retry.slice_count,storage_units=retry.storage_units,current=retry.current,
 read_slice=function(i)local row=retry.read_slice(i);row.recorded.returns[1].range_m=6.0001;return row end}
local w=assert(C.prepare(broken,'career-1',hash));local event
repeat event=w.step(256) until event~='progress' and event~='chunk'
assert(event=='failed')
local w2=assert(C.prepare(retry,'career-1',hash));assert(w2.step(1)=='progress')
assert(retry.pause());assert(w2.step(1)=='stale_lease')
assert(J.encode(b.snapshot())==before)
print('GSA_MTA_RAIN_CHUNKS_PASS 8')
