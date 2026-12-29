local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks'}) do dofile(root..'/core/'..name..'.lua') end
dofile(root..'/server/rain_protection.lua')
local J,P=GSA.codec,GSA.rain_protection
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

local reads,callbacks,markers,chunk_callbacks={},{},{},{}
local career_step={id='a1',contract='HIST-08',state='accepted',expired=false}
local function active(p,who) assert(p==player and who==owner); return career_step end
local function bind_store(career,assignment)
    assert(career==owner.name and assignment==career_step.id)
    return {
        read=function(batch,done)
            reads[#reads+1]={career,assignment,batch}
            callbacks[#callbacks+1]=done
        end,
        read_chunk=function(receipt,index,done)
            assert(receipt.manifest.assignment_id==assignment)
            chunk_callbacks[#chunk_callbacks+1]={index,done}
        end
    }
end
local function record(assignment,batch,raw)
    local manifest={kind='gsa-mta-hist08-chunks/1',contract='HIST-08',assignment_id=assignment,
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
assert(not P.bind(player,nil,active) and not P.bind(player,bind_store,nil))
attempt(adapter,first); respond(true,nil)
assert(markers[#markers]==false and writes==0)
local bad_clock=record('a1','batch','payload');bad_clock.saved_at=0/0
attempt(adapter,first); respond(true,bad_clock)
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
assert(#key<128 and key:match('^gsa%.story%.hist08%.protected%.v1%.') and values[b][key]==nil)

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
print('GSA_MTA_RAIN_PROTECTION_PASS')

owner=b
local mark,open=assert(P.bind(player,bind_store,active))
-- A committed batch with no independent mark is not selectable.
local pending_record=record('a2','pending-only','raw')
pending_record.manifest.chunks={{bytes=2,sha256=digest('ra')},{bytes=1,sha256=digest('w')}}
pending_record.sha256=digest(J.encode(pending_record.manifest))
local stream=false
local function opened(value) stream=value or false end
open('a2','pending-only',opened)
assert(not stream and #callbacks==0)
attempt(mark,pending_record); respond(true,pending_record)
assert(markers[#markers] and writes==6)
open('a2','pending-only',opened); respond(true,second)
assert(not stream)
open('a2','pending-only',opened); owner=a; respond(true,pending_record); owner=b
assert(not stream)

local delivered={}
local function bytes(ok,data) delivered[#delivered+1]={ok,data} end
local function chunk(index, payload, accepted)
    local call=assert(table.remove(chunk_callbacks,1))
    assert(call[1]==index)
    call[2](accepted,payload)
    call[2](accepted,payload)
end
open('a2','pending-only',opened); respond(true,pending_record)
assert(stream)
stream.read_next(bytes); stream.read_next(bytes)
assert(#chunk_callbacks==1 and delivered[1][1]==false)
chunk(1,'ra',true)
stream.read_next(bytes)
chunk(2,'w',true)
stream.read_next(bytes)
assert(#delivered==4 and delivered[2][1] and delivered[2][2]=='ra'
    and delivered[3][1] and delivered[3][2]=='w' and delivered[4][1] and delivered[4][2]==nil)
stream.read_next(bytes)
assert(not delivered[5][1] and #chunk_callbacks==0)

open('a2','pending-only',opened); respond(true,pending_record)
stream.read_next(bytes); chunk(1,'no',true) -- bytes must still agree with the manifest
assert(not delivered[#delivered][1])
stream.read_next(bytes)
assert(not delivered[#delivered][1] and #chunk_callbacks==0)
open('a2','pending-only',opened); respond(true,pending_record)
stream.read_next(bytes); career_step.expired=true; chunk(1,'ra',true)
assert(not delivered[#delivered][1])
career_step.expired=false
open('a2','pending-only',opened); respond(true,pending_record)
stream.read_next(bytes); chunk(1,nil,false)
assert(not delivered[#delivered][1])
open('a2','pending-only',opened); respond(true,pending_record)
stream.read_next(bytes)
local function account_marker()
    for k,v in pairs(values[b]) do
        if J.decode(v).id=='pending-only' then return k end
    end
end
values[b][assert(account_marker())]=nil
chunk(1,'ra',true)
assert(not delivered[#delivered][1])
open('a2','pending-only',opened)
assert(not stream and #callbacks==0 and writes==6)
print('GSA_MTA_RAIN_PROTECTED_STREAM_PASS')
