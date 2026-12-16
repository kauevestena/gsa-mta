local root=assert(arg[1])
for _,m in ipairs({'codec','science','tunnel_pose','tunnel_slice','tunnel_capture','tunnel_buffer',
    'tunnel_chunks','tunnel_async_transfer'}) do dofile(root..'/core/'..m..'.lua') end
local B,C,T=GSA.tunnel_buffer,GSA.tunnel_capture,GSA.tunnel_async_transfer
local function hash(bytes)
    local n=19
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',n)
end
local mount={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,0,0,1},time_offset_s=0}
local rack={calibrated=true,physical=mount,estimate=mount}
local function capture(tick)
    return assert(C.record(tick,'lidar-bench',{500656,7401820,100},0,rack,nil,false,function()
        return {{range_m=5,intensity=.5,number=1,total=1,rain=false}}
    end))
end
local buffer=B.new()
local first=capture(1)
assert(buffer:append(first,0,1)==1)
local queue,event={},nil
local at_unload,campaign_can_write=true,false
local commits,campaign_calls=0,0
local repo,stored={},{}
local held_commit_callback
local function schedule(fn) queue[#queue+1]=fn end
local function one()
    local call=assert(table.remove(queue,1))
    call()
end
local function all()
    local steps=0
    while #queue>0 do
        steps=steps+1
        assert(steps<100)
        one()
    end
end
local store={}
function store.stage(id,chunk,cb)
    repo[id]=repo[id] or {}
    local old=repo[id][chunk.ordinal]
    if not old then repo[id][chunk.ordinal]=chunk.bytes end
    schedule(function() cb(not old or old==chunk.bytes) end)
end
function store.commit(receipt,t,valid,cb)
    local id=receipt.manifest.id
    assert(valid() and #repo[id]==#receipt.manifest.chunks)
    if not stored[id] then
        receipt.saved_at=t
        stored[id]=receipt
        commits=commits+1
    end
    -- Completion of a durable commit is delivered independently of the
    -- vehicle, including after its pending generation no longer exists.
    if id=='lost-late' then held_commit_callback=function() cb(true,stored[id]) end
    else schedule(function() cb(true,stored[id]) end) end
end
local function protect(id,digest,cb)
    assert(stored[id].sha256==digest)
    campaign_calls=campaign_calls+1
    schedule(function() cb(campaign_can_write) end)
end
local function send(id)
    event=nil
    T.start(buffer,store,hash,id,42,schedule,function() return at_unload end,protect,function(ok,result)
        assert(event==nil,'duplicate completion')
        event={ok,result}
    end)
end

at_unload=false
send('out-of-range')
assert(event[2]=='unload_ineligible' and #queue==0 and buffer:counts()>0)
at_unload=true
T.start(buffer,store,hash,'bad-time',-1,schedule,function() return true end,protect,function(ok,result)
    assert(not ok and result=='invalid_transfer_clock' and #queue==0)
end)
send('tunnel-1')
assert(buffer:append(capture(2),0,1)==nil)
one() -- writes staged bytes; the DB acknowledgement arrives later.
at_unload=false
all()
assert(event[2]=='interrupted' and #buffer:pending_snapshot()==1 and commits==0)

at_unload=true
send('wrong-retry')
assert(event[2]=='resolve_prior_offload')
send('tunnel-1')
all()
assert(event[2]=='campaign_unverified' and commits==1 and campaign_calls==1 and buffer:counts()>0)
campaign_can_write=true
send('tunnel-1')
all()
assert(event[1] and event[2].return_count==#first.returns and event[2].released_storage_units==1)
assert(commits==1 and campaign_calls==2 and buffer:counts()==0 and stored['tunnel-1'].saved_at==42)
assert(buffer:append(capture(2),#first.returns,1)==1)

send('lost-late')
all()
assert(event==nil and held_commit_callback and commits==2 and campaign_calls==2)
assert(buffer:lose_pending()>0 and buffer:append(capture(3),#first.returns,1)==1)
held_commit_callback()
assert(event[2]=='interrupted' and campaign_calls==2 and #buffer:pending_snapshot()==1)
assert(buffer:pending_snapshot()[1].tick==3,'stale callback cleared the replacement vehicle')
assert(stored['lost-late']~=nil,'loss cannot remove durable data already committed')

send('last')
all()
assert(event[1] and commits==3 and campaign_calls==3 and buffer:counts()==0)
print('PASS HIST-06 async lease: interrupted staging, retry, campaign write and stale callback isolation')

-- Delay each storage acknowledgement, release it out of order, and keep
-- driving the producer. A concurrent store cannot publish partial input.
local packed_buffer=B.new()
for tick=1,160 do assert(packed_buffer:append(capture(tick),0,4)~=nil) end
local payload_count=packed_buffer:counts()
local delayed,queued={},{}
local active,peak,staged,commit_count=0,0,0,0
local ok_result
local delayed_store={}
function delayed_store.stage(_,chunk,done)
    active=active+1
    staged=staged+1
    peak=math.max(active,peak)
    assert(active<=4 and delayed[chunk.ordinal]==nil)
    delayed[chunk.ordinal]=function()
        active=active-1
        done(true)
    end
end
function delayed_store.commit(r,t,valid,done)
    assert(active==0 and #r.manifest.chunks==staged and valid())
    commit_count=commit_count+1
    r.saved_at=t
    done(true,r)
end
T.start(packed_buffer,delayed_store,hash,'overlap',9,
    function(fn) queued[#queued+1]=fn end,
    function() return true end,
    function(_,_,ack)
        assert(packed_buffer:counts()==payload_count)
        ack(true)
    end,
    function(ok,result)
        assert(ok and result.return_count==payload_count)
        ok_result=result
    end)
for _=1,1000 do
    if #queued>0 then table.remove(queued,1)()
    elseif active>0 then
        local highest=0
        for ordinal in pairs(delayed) do highest=math.max(highest,ordinal) end
        local ack=assert(delayed[highest])
        delayed[highest]=nil
        ack()
    else break end
end
assert(ok_result and packed_buffer:counts()==0 and peak==4 and commit_count==1)
print('PASS HIST-06 overlapping stage writes: four-write ceiling and ordered-manifest commit after all acknowledgements')

local failing_buffer=B.new()
for tick=1,100 do assert(failing_buffer:append(capture(tick),0,4)~=nil) end
local pending_count=failing_buffer:counts()
local fifo,acks={},{}
local endings=0
local failing={
    stage=function(_,_,done) acks[#acks+1]=done end,
    commit=function() error('failed or outstanding writes must never commit') end,
}
local function queue_later(fn) fifo[#fifo+1]=fn end
T.start(failing_buffer,failing,hash,'stage-fault',7,queue_later,function() return true end,
    function() error('failed stage cannot mark campaign') end,
    function(ok,why)
        assert(not ok and why=='stage_unverified')
        endings=endings+1
    end)
while #fifo>0 do table.remove(fifo,1)() end
assert(#acks==4)
acks[2](false)
for i,ack in ipairs(acks) do if i~=2 then ack(true) end end
assert(#fifo==0 and endings==1 and failing_buffer:counts()==pending_count)
local unwanted,reason=failing_buffer:lease_pending('other-id')
assert(unwanted==nil and reason=='resolve_prior_offload')
print('PASS HIST-06 failed overlapped write: late acknowledgements cannot publish or release pending')
