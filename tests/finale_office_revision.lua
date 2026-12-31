-- API double: the companion Python test executes every literal SQL query.
GSA={finale_sector_chunks={},codec={}}
local db,queue,answers={}, {}, {}
local active=true
function dbConnect(kind,path,_,__,options)
    assert(kind=='sqlite' and path==':/gsa-hist11-staging-v1.sqlite')
    assert(options=='share=0;batch=0;log=0')
    return db
end
function destroyElement() error('unexpected close') end
function dbQuery(callback,_,conn,sql,...)
    assert(conn==db)
    local reply=table.remove(answers,1)
    assert(reply,'unexpected query')
    if reply.scope then
        assert(sql:find('COALESCE(v.generation,0)',1,true))
        assert(sql:find('registration_gap',1,true))
        assert(select('#',...)==1 and (...)==reply.scope)
    else assert(sql:find('CREATE',1,true)) end
    if reply.reject then return false end
    queue[#queue+1]=function() callback(reply) end
    return true
end
function dbPoll(handle,wait) assert(wait==0);return handle.rows end
local function flush()
    while #queue>0 do table.remove(queue,1)() end
    assert(#answers==0)
end
for i=1,8 do answers[i]={rows={}} end
dofile('resources/gsa/server/finale_chunk_staging.lua')
local store
GSA.finale_chunk_staging.open(function(ok,_,conn,__,___,____,registrations)
    assert(ok and conn==db);store=assert(registrations)
end)
flush();assert(store)
local current=function() return active end
local seen=0
local function check(revision,result,reason,row,stale)
    local called=0
    if row then answers={{scope='career/assignment',rows=row}} end
    store.verify_revision('career','assignment',revision,current,function(ok,why)
        assert(ok==result and why==reason);called=called+1
    end)
    if stale then active=false end
    flush();active=true
    assert(called==1);seen=seen+1
end
check('0',true,nil,{{generation=0,registration_gap=0}})
check('6',true,nil,{{generation=6,registration_gap=0}})
check('5',nil,'selection_changed',{{generation=6,registration_gap=0}})
check('6',nil,'registration_gap',{{generation=6,registration_gap=1}})
check('6',nil,'selection_changed',{{generation=6,registration_gap=0}},true)
check('6',nil,'invalid_snapshot',{{generation=6,registration_gap=0},{generation=6,registration_gap=0}})
check('6',nil,'invalid_snapshot',{{generation=9007199254740992,registration_gap=0}})
check('06',nil,'invalid_revision')
check('-1',nil,'invalid_revision')
check('',nil,'invalid_revision')
active=false;check('6',nil,'selection_changed')
print('GSA_MTA_FINALE_OFFICE_REVISION_READBACK_PASS '..seen)
