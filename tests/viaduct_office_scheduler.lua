local root=assert(arg[1])
GSA={viaduct_protection={},viaduct_recorded_office={}}
local queued,tick={},0
local fail_timer=false
function getTickCount() return tick end
function setTimer(fn, delay, repetitions)
    assert(delay==25 and repetitions==1 and #queued==0)
    if fail_timer then return false end
    queued[#queued+1]=fn
    return true
end
local function drain()
    local next_timer=table.remove(queued,1)
    assert(next_timer)
    next_timer()
end
dofile(root..'/server/viaduct_office_read.lua')
local R=GSA.viaduct_office_read
local history={}
local function unreachable() error('unexpected native scheduler failure') end
local a,close_a=R.native_schedule(unreachable)
local b,close_b=R.native_schedule(unreachable)
for i=1,20 do a(function() history[#history+1]=i end) end
b(function() history[#history+1]=21 end)
assert(#queued==1)
drain()
assert(#history==16 and #queued==1 and history[16]==16)
drain()
assert(#history==21 and #queued==0 and history[21]==21)
a(function()
    history[#history+1]=22
    tick=tick+2
    a(function() history[#history+1]=24 end)
end)
b(function() history[#history+1]=23 end)
drain()
assert(history[#history]==22 and #queued==1)
drain()
assert(#queued==0 and history[23]==23 and history[24]==24)
a(function() error('abandoned continuation executed') end)
close_a()
b(function() close_b(); history[#history+1]=25 end)
b(function() error('closed sibling continuation executed') end)
drain()
assert(#queued==0 and history[25]==25)
local raised=0
local broken=R.native_schedule(function(reason)
    assert(reason=='office_schedule_failed')
    raised=raised+1
    error('broken failure observer must not strand the queue')
end)
local sibling,close_sibling=R.native_schedule(unreachable)
broken(function() error('broken continuation') end)
broken(function() error('broken ticket reopened') end)
sibling(function() history[#history+1]=26;close_sibling() end)
drain()
assert(raised==1 and #queued==0 and history[26]==26)
local failed=0
fail_timer=true
local c,close_c=R.native_schedule(function() failed=failed+1 end)
c(function() error('unavailable timer executed') end)
c(function() error('failed schedule reopened') end)
close_c()
assert(failed==1 and #queued==0)
local old=R.start
local done=0
R.start=function(player,bind,active,shot,schedule,finish)
    assert(player=='player' and bind=='binder' and active=='assignment' and shot=='snapshot')
    schedule(function() finish(true,'unexpected') end)
    -- An asynchronous late callback cannot override the scheduling failure.
    finish(true,'late')
end
R.start_native('player','binder','assignment','snapshot',function(ok,reason)
    assert(not ok and reason=='office_schedule_unavailable')
    done=done+1
end)
assert(done==1)
R.start=old
print('GSA_MTA_VIADUCT_NATIVE_SCHEDULER_PASS')
