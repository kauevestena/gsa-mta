local root=assert(arg[1])
for _,name in ipairs({'codec','viaduct_chunks'}) do dofile(root..'/core/'..name..'.lua') end
dofile(root..'/server/viaduct_protection.lua')
local J,P=GSA.codec,GSA.viaduct_protection
local function digest(bytes)
    local n=7
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end

local player,a,b={},{name='alice'},{name='bob'}
local logged_in=true
local owner=a
local values,writes={[a]={},[b]={}},0
local write_mode='ok'
function isElement(p) return logged_in and p==player end
function getElementType(p) assert(p==player); return 'player' end
function getPlayerAccount(p) assert(p==player); return owner end
function isGuestAccount(account) return account.guest==true end
function getAccountName(account) return account.name end
function getAccountData(account,key) return values[account][key] or false end
function setAccountData(account,key,val)
    writes=writes+1
    if write_mode=='fail' then return false end
    if write_mode=='ok' then values[account][key]=val end
    return true
end
function hash(kind,bytes) assert(kind=='sha256'); return digest(bytes) end

local reads,callbacks,markers={},{},{}
local career_step={id='a1',contract='HIST-07',state='accepted',expired=false}
local function active(p,who) assert(p==player and who==owner); return career_step end
local function bind_store(career,assignment)
    assert(career==owner.name and assignment==career_step.id)
    return {read=function(batch,done)
        reads[#reads+1]={career,assignment,batch}
        callbacks[#callbacks+1]=done
    end}
end
local function record(assignment,batch,raw)
    local manifest={kind='gsa-mta-hist07-chunks/1',contract='HIST-07',assignment_id=assignment,
        id=batch,total_bytes=#raw,chunks={{bytes=#raw,sha256=digest(raw)}}}
    return {manifest=manifest,sha256=digest(J.encode(manifest)),saved_at=9}
end
local function result(marker) markers[#markers+1]=marker or false end
local first=record('a1','batch','payload')
local function attempt(adapter,rec)
    adapter(rec.manifest.assignment_id,rec.manifest.id,rec.sha256,result)
end
local function respond(ok,value)
    local fn=assert(table.remove(callbacks,1))
    fn(ok,value); fn(ok,value) -- DB callback retry cannot duplicate writes or acknowledgement.
end
local adapter=assert(P.bind(player,bind_store,active))
attempt(adapter,first); respond(true,nil)
assert(markers[#markers]==false and writes==0)
attempt(adapter,first); respond(true,record('a2','batch','payload'))
assert(markers[#markers]==false and writes==0)
attempt(adapter,first); respond(true,record('a1','batch','other payload'))
assert(markers[#markers]==false and writes==0)
attempt(adapter,first); career_step.expired=true; respond(true,first)
assert(markers[#markers]==false and writes==0)
career_step.expired=false
attempt(adapter,first); owner=b; respond(true,first); owner=a
assert(markers[#markers]==false and writes==0)
attempt(adapter,first); career_step.state='delivered'; respond(true,first)
assert(markers[#markers]==false and writes==0)
career_step.state='collecting'
attempt(adapter,first); logged_in=false; respond(true,first); logged_in=true
assert(markers[#markers]==false and writes==0)
write_mode='fail'
attempt(adapter,first); respond(true,first)
assert(markers[#markers]==false and writes==1)
write_mode='lost'
attempt(adapter,first); respond(true,first)
assert(markers[#markers]==false and writes==2)
write_mode='ok'
career_step.state='rework'
attempt(adapter,first); respond(true,first)
local marker=markers[#markers]
assert(marker.assignment_id=='a1' and marker.id=='batch' and marker.sha256==first.sha256
    and marker.stage=='protected' and writes==3)
local key=assert(next(values[a]))
assert(#key<128 and values[b][key]==nil)

-- Simulate a resource reload: only account storage and committed data remain.
adapter=assert(P.bind(player,bind_store,active))
attempt(adapter,first); respond(true,first)
assert(J.encode(markers[#markers])==J.encode(marker) and writes==3)
local different=record('a1','batch','different contents')
attempt(adapter,different); respond(true,different)
assert(markers[#markers]==false and writes==3 and values[a][key]==J.encode(marker))
values[a][key]='malformed persisted marker'
attempt(adapter,first); respond(true,first)
assert(markers[#markers]==false and writes==3 and values[a][key]=='malformed persisted marker')
career_step.id='a2'
local second=record('a2','batch','payload')
attempt(adapter,first)
assert(#callbacks==0 and markers[#markers]==false)
attempt(adapter,second); respond(true,second)
assert(markers[#markers].assignment_id=='a2' and writes==4)
owner=b
attempt(adapter,second)
assert(#callbacks==0 and markers[#markers]==false)
adapter=assert(P.bind(player,bind_store,active))
attempt(adapter,second); respond(true,second)
assert(reads[#reads][1]=='bob' and markers[#markers].assignment_id=='a2' and writes==5)
owner={name='guest',guest=true}
assert(not P.bind(player,bind_store,active))
print('GSA_MTA_VIADUCT_PROTECTION_PASS')
