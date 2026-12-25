-- Exercise the native adapter's callback contract. SQL statement semantics
-- are separately exercised by the disk-backed Python test.
GSA={}
local pending={}
local payloads,manifests={},{}
local fault=nil
local queries=0
local invocations=0

function hash(kind,bytes)
    assert(kind=='sha256')
    if bytes=='12345' then return string.rep('1',64) end
    local n=17
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',n)
end
function dbConnect(kind,path,user,password,options)
    assert(kind=='sqlite' and path==':/gsa-hist05-photo-batches-v1.sqlite')
    assert(options:match('batch=0') and options:match('log=0'))
    return fault~='open_error' and {} or false
end
function destroyElement() end
local function k(c,b) return c..'/'..b end
local function result(sql,p)
    if sql:match('CREATE TABLE') then return {},0 end
    if sql:match('INSERT OR IGNORE INTO photo_payloads') then
        local id=k(p[1],p[2])
        if payloads[id] or manifests[id] then return {},0 end
        assert(p[8]==p[1] and p[9]==p[2])
        payloads[id]={contract=p[3],payload=p[4],digest=p[5],octets=p[6],staged_at=p[7]}
        return {},1
    elseif sql:match('AS batch_text,MAX%(has_payload%)') then
        assert(p[1]==p[4] and p[2]==p[5] and p[3]==p[6] and p[2]==#p[3])
        local prefix=p[1]..'/'..p[3]
        local result={}
        for id in pairs(payloads) do
            if id:sub(1,#prefix)==prefix then
                result[id]={batch_text='b:'..id:sub(#p[1]+2),has_payload=1,has_manifest=0}
            end
        end
        for id in pairs(manifests) do
            if id:sub(1,#prefix)==prefix then
                local entry=result[id] or {batch_text='b:'..id:sub(#p[1]+2),has_payload=0}
                entry.has_manifest=1;result[id]=entry
            end
        end
        local out={}
        for _,r in pairs(result) do out[#out+1]=r end
        table.sort(out,function(a,b)return a.batch_text<b.batch_text end)
        while #out>4097 do out[#out]=nil end
        if fault=='inventory_bad' then out[1]={batch_text='b:wrong',has_payload=1,has_manifest=1} end
        return out,0
    elseif sql:match('LEFT JOIN photo_manifest') then
        local id=k(p[1],p[2])
        local r=payloads[id];if not r then return {},0 end
        local m=manifests[id]
        return {{contract=r.contract,payload_text="p:"..r.payload,digest_text="h:"..r.digest,octets=r.octets,staged_at=r.staged_at,
            manifest_present=m and 1 or 0,committed_contract=m and m.contract,
            committed_digest_text=m and ("h:"..m.digest),committed_at=m and m.saved_at}},0
    elseif sql:match('INSERT OR IGNORE INTO photo_manifest') then
        local id=k(p[2],p[3]);local r=payloads[id]
        if manifests[id] or not r or r.digest~=p[4] or r.octets~=p[5]
            or #r.payload~=r.octets or r.payload~=p[6] then return {},0 end
        manifests[id]={contract=r.contract,digest=r.digest,saved_at=p[1]}
        if fault=='lost_ack' then return false,0 end
        return {},1
    elseif sql:match('AS digest_text,saved_at FROM photo_manifest') then
        local m=manifests[k(p[1],p[2])]
        return m and {{contract=m.contract,digest_text="h:"..m.digest,saved_at=m.saved_at}} or {},0
    elseif sql:match('JOIN photo_manifest') then
        local id=k(p[1],p[2]);local r,m=payloads[id],manifests[id]
        if not r or not m or r.digest~=m.digest or r.contract~=m.contract then return {},0 end
        return {{payload_text="p:"..r.payload,digest_text="h:"..r.digest,octets=r.octets,staged_at=r.staged_at,saved_at=m.saved_at}},0
    end
    error("unexpected SQL "..sql)
end
function dbQuery(cb,cbargs,db,sql,...)
    queries=queries+1
    if fault=='query_error' then return false end
    local p={...}
    pending[#pending+1]=function()
        local rows,affected=result(sql,p)
        cb({rows=rows,affected=affected})
    end
    return {}
end
function dbPoll(h,timeout)
    assert(timeout==0,'database callback must never block server')
    return h.rows,h.affected
end
local function flush()
    while #pending>0 do local cb=table.remove(pending,1);cb() end
end
local function call(method,...)
    local seen,ok,value=0,nil,nil
    local args={...}
    args[#args+1]=function(good,data)
        seen=seen+1;invocations=invocations+1;ok=good;value=data
    end
    local unpack_values=table.unpack or unpack
    method(unpack_values(args))
    assert(seen<=1)
    flush()
    assert(seen==1,'callback missing or duplicated')
    return ok,value
end
dofile('resources/gsa/server/bus_photo_store.lua')
local DB=GSA.bus_photo_store
fault='open_error'
assert(not call(DB.open))
fault=nil
local ok,bind=call(DB.open);assert(ok and bind and bind('invalid career')==nil)
local a,b=assert(bind('career-a')),assert(bind('career-b'))
local bytes='{"name":"São Datum","quality":false}'
local digest=hash('sha256',bytes)
local supplied={id='batch',contract='HIST-05',stage='offloading',bytes=bytes,sha256=digest,saved_at_s=1}
local before=queries
assert(not call(a.stage,{id='batch',contract='HIST-05',stage='offloading',bytes=bytes,sha256='wrong',saved_at_s=1}))
assert(queries==before)
local good,row=call(a.stage,supplied)
assert(good and row.stage=='offloading' and row.bytes==bytes and row.saved_at_s==1)
assert(select(2,call(a.read_protected,'batch'))==nil)
assert(select(2,call(a.read_manifest,'batch'))==nil)
local other='different'
assert(not call(a.stage,{id='batch',contract='HIST-05',stage='offloading',bytes=other,sha256=hash('sha256',other),saved_at_s=2}))
assert(call(b.stage,{id='batch',contract='HIST-05',stage='offloading',bytes=other,sha256=hash('sha256',other),saved_at_s=2}))
assert(not call(a.commit,'batch',other,hash('sha256',other),3,function()return true end))
before=queries
assert(not call(a.commit,'batch',bytes,digest,3,function()return false end))
assert(queries==before)
fault='lost_ack'
assert(not call(a.commit,'batch',bytes,digest,4,function()return true end))
fault=nil
assert(select(2,call(a.read_protected,'batch')).protected_at_s==4)
local yes,receipt=call(a.commit,'batch',bytes,digest,8,function()return true end)
assert(yes and receipt.stage=='protected' and receipt.saved_at_s==4 and receipt.registered_at_s==1)
assert(select(2,call(a.read_manifest,'batch')).committed_at_s==4)
assert(select(2,call(b.read_protected,'batch'))==nil)
payloads['career-a/batch'].payload=bytes..' '
assert(not call(a.read_protected,'batch'))
assert(not call(a.read,'batch'))
assert(not call(a.read,'bad id'))
assert(not call(a.stage,{id='batch',contract='HIST-06',stage='offloading',bytes=bytes,sha256=digest,saved_at_s=7}))
local numeric='12345'
local numeric_digest=hash('sha256',numeric)
assert(call(b.stage,{id='numeric',contract='HIST-05',stage='offloading',bytes=numeric,sha256=numeric_digest,saved_at_s=20}))
assert(call(b.commit,'numeric',numeric,numeric_digest,21,function()return true end))
assert(select(2,call(b.read_protected,'numeric')).bytes==numeric)
assert(select(2,call(b.read_manifest,'numeric')).sha256==numeric_digest)
-- Exact assignment namespace: no SQL wildcard interpretation, no other
-- career, no implicit claim that an orphan manifest is protected.
local function seed(store,id,committed)
    assert(call(store.stage,{id=id,contract='HIST-05',stage='offloading',bytes=bytes,sha256=digest,saved_at_s=25}))
    if committed then assert(call(store.commit,id,bytes,digest,26,function()return true end)) end
end
seed(a,'3-a_b-01',true);seed(a,'3-a_b-02',false)
seed(a,'3-axb-01',true);seed(a,'4-a_bx-01',true);seed(b,'3-a_b-01',true)
manifests['career-a/3-a_b-03']={contract='HIST-05',digest=digest,saved_at=26}
local listed,inventory=call(a.list_assignment,'a_b')
assert(listed and #inventory==3)
assert(inventory[1].id=='3-a_b-01' and inventory[1].has_payload and inventory[1].has_manifest)
assert(inventory[2].id=='3-a_b-02' and inventory[2].has_payload and not inventory[2].has_manifest)
assert(inventory[3].id=='3-a_b-03' and not inventory[3].has_payload and inventory[3].has_manifest)
assert(#select(2,call(b.list_assignment,'a_b'))==1 and #select(2,call(a.list_assignment,'nope'))==0)
assert(not call(a.list_assignment,'invalid id'))
fault='inventory_bad';assert(not call(a.list_assignment,'a_b'))
fault=nil
for i=1,4097 do payloads['career-a/4-many-'..i]={} end
assert(not call(a.list_assignment,'many'))
for i=1,4097 do payloads['career-a/4-many-'..i]=nil end
fault='query_error'
assert(not call(a.list_assignment,'a_b'))
print('GSA_MTA_BUS_ASSIGNMENT_INVENTORY_PASS 8')
fault='query_error'
assert(not call(b.read,'batch'))
assert(invocations>=19)
print('GSA_MTA_BUS_PHOTO_STORE_CALLBACK_PASS')
-- Tests may compose the actual adapter with this same disposable API double.
return {flush=flush,bind=bind,set_fault=function(v) fault=v end,payloads=payloads,manifests=manifests}
