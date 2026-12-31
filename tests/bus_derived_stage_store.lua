-- Native API double, not a live MTA runtime. The Python companion
-- executes the actual SQL in SQLite independently of this callback test.
GSA={}
local q,answers={},{}
local db={};local closed=0
function dbConnect(kind,path,_,__,options)
 assert(kind=='sqlite' and path==':/gsa-hist05-private-derivatives-v1.sqlite')
 assert(options=='share=0;batch=0;log=0');return db
end
function destroyElement(e)assert(e==db);closed=closed+1 end
function hash(algorithm,bytes)assert(algorithm=='sha256');return string.rep(bytes=='123' and '1' or '2',64)end
local reject=false
function dbQuery(fn,_,conn,sql,...)
 assert(conn==db and type(sql)=='string')
 if reject then reject=false;return false end
 local a=table.remove(answers,1);assert(a,'unexpected query')
 local args={...};if a.args then assert(#args==#a.args);for i,v in ipairs(args) do assert(v==a.args[i])end end
 local handle={rows=a.rows or {},affected=a.affected,polls=0}
 q[#q+1]=function()
  fn(handle);fn(handle) -- duplicate callback cannot poll or complete twice
  assert(handle.polls==1)
 end
 return true
end
function dbPoll(h,delay)assert(delay==0);h.polls=h.polls+1;return h.rows,h.affected end
local function flush()while #q>0 do table.remove(q,1)()end;assert(#answers==0)end
local f=assert(io.open('resources/gsa/meta.xml','rb'));local xml=f:read('*a');f:close()
assert(xml:find('<script src="server/bus_derived_stage_store.lua" type="server" />',1,true))
dofile('resources/gsa/server/bus_derived_stage_store.lua')
local bind
-- Two concurrent callers must wait for the single verified startup sweep.
local concurrent
answers={{},{},{},{rows={{total=0}}}}
GSA.bus_derived_stage_store.open(function(ok,b,conn)assert(ok and conn==db and not bind);bind=b end)
GSA.bus_derived_stage_store.open(function(ok,b,conn)assert(ok and conn==db and not concurrent);concurrent=b end)
assert(not bind and not concurrent)
flush()
assert(bind and concurrent)
-- Later opens use schema only; no sweep can touch an active preview.
answers={{}}
local late=false
GSA.bus_derived_stage_store.open(function(ok,b,conn)assert(ok and b and conn==db);late=true end)
flush();assert(late)
assert(bind and not bind('bad/name','a'))
local api=assert(bind('career','assignment'))
local bound_career,bound_assignment=api.scope();assert(bound_career=='career' and bound_assignment=='assignment')
local scope,id='career/assignment','stage1'
local function check(expected,invoke)
 local calls=0
 invoke(function(ok,row)calls=calls+1;assert(ok==expected);if type(row)=='table' then assert(row.bytes=='123' and row.sha256==string.rep('1',64)) end end)
 flush();assert(calls==1)
end
answers={{args={scope,id},affected=1}}
check(true,function(done)api.begin(id,done)end)
answers={{args={scope,id},affected=0}}
check(false,function(done)api.begin(id,done)end)
local row={id='sample',bytes='123',sha256=string.rep('1',64)}
answers={{args={scope,id,1,row.id,row.bytes,row.sha256,scope,id,scope,id,1},affected=1}}
check(true,function(done)api.append(id,1,row,done)end)
check(false,function(done)api.append(id,2,{id='bad',bytes='123',sha256=string.rep('2',64)},done)end)
answers={{args={scope,id,1},rows={{sample_text='i:sample',payload_text='p:123',digest_text='h:'..row.sha256}}}}
check(true,function(done)api.read(id,1,done)end)
answers={{args={scope,id,1},rows={{sample_text='i:sample',payload_text='p:123',digest_text='h:'..string.rep('2',64)}}}}
check(false,function(done)api.read(id,1,done)end)
answers={{args={row.bytes,row.sha256,scope,id,scope,id,1,scope,id,1},affected=1}}
check(true,function(done)api.seal(id,row.bytes,row.sha256,1,done)end)
answers={{args={scope,id,0},rows={{sample_text='i:',payload_text='p:123',digest_text='h:'..row.sha256}}}}
check(true,function(done)api.read_manifest(id,done)end)
answers={{args={scope,id}},{args={scope,id},rows={{total=0}}}}
check(true,function(done)api.discard(id,done)end)
answers={{args={scope,id}},{args={scope,id},rows={{total=1}}}}
check(false,function(done)api.discard(id,done)end)
reject=true;check(false,function(done)api.begin(id,done)end)
reject=true;check(false,function(done)GSA.bus_derived_stage_store.open(done)end)
assert(closed==1)
print('GSA_MTA_BUS_DERIVED_PRIVATE_STAGE_CALLBACK_PASS 12')

-- A failed post-delete count does not grant a bind; retry before any active session.
dofile('resources/gsa/server/bus_derived_stage_store.lua')
answers={{},{},{rows={{total=1}}}}
local failed=false
GSA.bus_derived_stage_store.open(function(ok,b)assert(not ok and b==nil);failed=true end)
flush();assert(failed and closed==2)
answers={{},{},{rows={{total=0}}}}
local retried=false
GSA.bus_derived_stage_store.open(function(ok,b)assert(ok and b);retried=true end)
flush();assert(retried)
print('GSA_MTA_BUS_PREVIEW_STARTUP_RECOVERY_PASS 5')

-- An exceptional first callback cannot strand another connection in the
-- detached recovery cohort. Preserve errors instead of concealing them.
local function exceptional_cohort(total)
 dofile('resources/gsa/server/bus_derived_stage_store.lua')
 answers={{},{},{},{rows={{total=total}}}}
 local first,second=0,0
 local before=closed
 local success=total==0
 GSA.bus_derived_stage_store.open(function(ok,b,conn)
  assert(ok==success and (b~=nil)==success and (conn~=nil)==success)
  first=first+1
  error('caller witness')
 end)
 GSA.bus_derived_stage_store.open(function(ok,b,conn)
  assert(ok==success and (b~=nil)==success and (conn~=nil)==success)
  second=second+1
 end)
 local ok,reason=pcall(flush)
 assert(not ok and tostring(reason):find('caller witness',1,true))
 assert(first==1 and second==1 and #q==0 and #answers==0)
 assert(closed==before+(success and 0 or 2))
 answers=success and {{}} or {{},{},{rows={{total=0}}}}
 local later=false
 GSA.bus_derived_stage_store.open(function(good,b,conn)
  assert(good and b and conn==db);later=true
 end)
 flush();assert(later)
end
exceptional_cohort(0)
exceptional_cohort(1)
print('GSA_MTA_BUS_PREVIEW_RECOVERY_FANOUT_PASS 2')
