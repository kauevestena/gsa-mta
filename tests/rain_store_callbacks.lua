-- Portable witness of native adapter boundaries and callback sequencing.
-- Exact disk-backed SQL is tested independently by rain_chunk_store_sql.py.
local root=assert(arg[1])
for _,n in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks'}) do dofile(root..'/core/'..n..'.lua') end
local J,C=GSA.codec,GSA.rain_chunks
local database,match,wait={},nil,nil
local statements={}
for name,sql in io.open(root..'/server/rain_chunk_store.lua','rb'):read('*a'):gmatch('local ([%w_]+)=%[%[(.-)%]%]') do
    statements[sql:gsub('^\n','',1)]=name
end
-- Deterministic hash stub for exact routing assertions, not production SHA.
function hash(kind,bytes)
    assert(kind=='sha256')
    local n=0
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function sha(bytes) return hash('sha256',bytes) end
function dbConnect(driver,path)
    assert(driver=='sqlite' and path==':/gsa-hist08-chunks-v1.sqlite')
    return database
end
function dbQuery(callback,params,db,sql,...)
    assert(db==database and #params==0 and wait==nil)
    wait=callback
    match={assert(statements[sql]),...}
    return true
end
function dbPoll(handle,t)
    assert(t==0)
    return handle.rows,handle.affected
end
local function take(name,...)
    local args={...}
    assert(match and match[1]==name,match and match[1] or 'no SQL pending')
    for i,p in ipairs(args) do assert(p==match[i+1],name..' argument '..i) end
    local cb=wait
    match,wait=nil,nil
    return function(rows,affected) cb({rows=rows,affected=affected}) end
end

dofile(root..'/server/rain_chunk_store.lua')
local bind
GSA.rain_chunk_store.open(function(ok,fn,db) assert(ok and db==database); bind=fn end)
take('create_chunks')({},0)
take('create_manifest')({},0)
assert(bind('career/invalid','A')==nil)
local a,b=assert(bind('career-A','rain-A')),assert(bind('career-A','rain-B'))
local scope,id='career-A/rain-A','batch-1'
local bytes='raw measured chunk'
local chunk={ordinal=1,bytes=bytes,sha256=sha(bytes)}
local manifest={kind='gsa-mta-hist08-chunks/1',contract='HIST-08',assignment_id='rain-A',
    id=id,total_bytes=#bytes,chunks={{bytes=#bytes,sha256=chunk.sha256}}}
local body=J.encode(manifest)
local prepared={manifest=manifest,sha256=sha(body)}
local function allow() return true end
local function reject(ok) assert(ok==false) end

a.stage(id,chunk,function(ok) assert(ok) end)
take('stage',scope,id,1,bytes,chunk.sha256,#bytes,scope,id)({},1)
a.stage(id,chunk,reject)
take('stage',scope,id,1,bytes,chunk.sha256,#bytes,scope,id)({},0)
take('staged_entry',scope,id,1)({{payload='not the same',digest=chunk.sha256,octets=#bytes}},0)
b.commit(prepared,23,allow,reject)
assert(wait==nil,'a sibling cannot commit this receipt')
a.commit(prepared,23,allow,reject)
take('inspect',scope,id)({},0)
assert(wait==nil,'no publish for a partial batch')
local eligible=true
a.commit(prepared,23,function() return eligible end,reject)
eligible=false
local row={ordinal=1,digest=chunk.sha256,octets=#bytes}
take('inspect',scope,id)({row},0)
assert(wait==nil,'no publish after invalidation wins')
local committed
a.commit(prepared,23,allow,function(ok,receipt) assert(ok); committed=receipt end)
take('inspect',scope,id)({row},0)
take('mark',scope,id,body,prepared.sha256,23,scope,id,1)({},1)
take('visible_manifest',scope,id)({{body=body,digest=prepared.sha256,saved_at=23}},0)
assert(committed and committed.saved_at==23)
b.read(id,function(ok,receipt) assert(ok and receipt==nil) end)
take('visible_manifest','career-A/rain-B',id)({},0)
b.read_chunk(committed,1,reject)
assert(wait==nil)
a.read_chunk(committed,1,reject)
take('visible_chunk',scope,id,1,prepared.sha256)({{payload=bytes..'x',digest=chunk.sha256}},0)
a.read_chunk(committed,1,function(ok,text) assert(ok and text==bytes) end)
take('visible_chunk',scope,id,1,prepared.sha256)({{payload=bytes,digest=chunk.sha256}},0)
assert(wait==nil)
print('GSA_MTA_RAIN_STORE_CALLBACKS_PASS scoped storage, checked publish and corrupt-byte rejection')
