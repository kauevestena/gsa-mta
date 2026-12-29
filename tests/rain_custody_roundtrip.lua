-- End-to-end witness of the prepared raw stream and independent account marker.
-- The store below is an asynchronous API double, not native MTA SQLite.
local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_chunk_decoder','rain_read_batch','rain_async_transfer'}) do
 dofile(root..'/core/'..n..'.lua')
end
dofile(root..'/server/rain_protection.lua')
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
local key=assert(next(values))
values[key]=nil
local denied
R.start(open,assignment,id,schedule,owns,function(ok,x) assert(not ok and x=='no_protected_batch');denied=true end)
drain();assert(denied)
print('GSA_MTA_RAIN_CUSTODY_ROUNDTRIP_PASS')
