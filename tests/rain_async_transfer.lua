local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_async_transfer'}) do dofile(root..'/core/'..name..'.lua') end
local J,C,B,T=GSA.codec,GSA.rain_chunks,GSA.rain_pending_buffer,GSA.rain_async_transfer

local function digest(bytes)
    local n=7
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local function buffer(tick)
    local queue=B.new()
    local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
        rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
        rack_needs_calibration=false}
    local resources={protected_returns=0,free_units=8,remaining_autonomy_s=10,gimbalina_fled=false}
    local function sample() return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}} end
    for i=tick,tick+23 do
        field.rack_needs_calibration=(i%2==0)
        assert(queue:capture(i,field,.2,0,resources,sample)~=nil)
    end
    return queue
end
local count_expected=3200 -- 24 ticks = 2 full 100-azimuth sweeps * 16 rays.

local assignment,id='career-rain-a','batch-a'
local ticks,writes,staged={}, {}, {}
local eligible,committed,mark,results,staged_max=true,nil,nil,{},0
local allow_commit=true
local function schedule(fn) ticks[#ticks+1]=fn end
local function drain()
    local work=0
    while #ticks>0 do
        local fn=table.remove(ticks,1)
        fn()
        work=work+1
        assert(work<1500)
    end
end
local store={}
function store.stage(batch, row, done)
    assert(batch==id and digest(row.bytes)==row.sha256)
    writes[#writes+1]={row=row,done=done}
    staged_max=math.max(staged_max,#writes)
end
function store.commit(item,t,valid,done)
    assert(#writes==0 and C.check_manifest(item,assignment,digest))
    local expected=item.manifest.chunks
    for i,c in ipairs(expected) do
        assert(staged[i] and staged[i].sha256==c.sha256 and #staged[i].bytes==c.bytes)
    end
    if not valid() or not allow_commit then return done(false) end
    if not committed then
        committed=J.decode(J.encode(item))
        committed.saved_at=t
    end
    assert(committed.sha256==item.sha256)
    schedule(function() done(true,J.decode(J.encode(committed))) end)
end
local function async_append()
    local callback=table.remove(writes,#writes)
    local i=callback.row.ordinal
    assert(not staged[i] or staged[i].bytes==callback.row.bytes)
    staged[i]=callback.row
    callback.done(true)
    callback.done(true) -- idempotent callback accounting
    drain()
end
local function start(queue, stamp, batch, active_assignment)
    T.start(queue,store,digest,active_assignment or assignment,batch or id,stamp,schedule,function(a)
        return eligible and a==assignment
    end,function(a,b,sha,done)
        assert(committed and a==assignment and b==id and sha==committed.sha256)
        assert(mark==nil)
        mark=done
    end,function(ok,detail)
        results[#results+1]={ok,detail}
    end)
end
local function send_all()
    drain()
    local steps=0
    while #writes>0 do
        async_append()
        steps=steps+1
        assert(steps<25)
    end
end
local function count(queue) return (queue:counts()) end

local q=buffer(200)
local raw_before=J.encode(q.snapshot())
eligible=false
start(q,10)
assert(#results==1 and results[1][2]=='unload_ineligible' and #ticks==0 and count(q)==count_expected)
eligible=true
start(q,0/0)
assert(results[2][2]=='invalid_transfer_clock')
start(q,11)
eligible=false
drain()
assert(results[3][2]=='interrupted' and #writes==0 and count(q)==count_expected)
local unused=assert(q:lease_pending('different-id'))
assert(unused.cancel_unwritten(),'pre-write cancellation should not freeze the old ID')

eligible=true
allow_commit=false
start(q,23)
send_all()
assert(staged_max==4 and results[4][2]=='commit_unverified' and committed==nil and count(q)==count_expected)
start(q,24,'different-id')
assert(results[5][2]=='resolve_prior_offload')
allow_commit=true
start(q,27)
send_all()
assert(mark and #results==5 and committed.saved_at==27 and count(q)==count_expected)
local wrong=mark
mark=nil
wrong({assignment_id='wrong',id=id,sha256=committed.sha256,stage='protected'})
assert(results[6][2]=='campaign_unverified' and count(q)==count_expected)
local original_digest=committed.sha256

start(q,31)
send_all()
assert(mark and #results==6 and committed.saved_at==27 and count(q)==count_expected)
local current=mark
mark=nil
wrong({assignment_id=assignment,id=id,sha256=original_digest,stage='protected'})
assert(count(q)==count_expected and #results==6,'earlier success callback affected later lease')
-- The pad no longer controls acknowledging an already-durable batch.
eligible=false
current({assignment_id=assignment,id=id,sha256=original_digest,stage='protected'})
assert(results[7][1] and results[7][2].released_storage_units==4
    and results[7][2].protected_at_s==27 and results[7][2].return_count==count_expected and count(q)==0)

local assembled={}
for i=1,#committed.manifest.chunks do assembled[i]=staged[i].bytes end
local decoded=J.decode(table.concat(assembled))
assert(decoded.assignment_id==assignment and decoded.contract=='HIST-08' and decoded.return_count==count_expected and J.encode(decoded.slices)==raw_before)

-- An externally cancelled vehicle replaces the lease while the campaign
-- write is pending. A late acknowledgement cannot remove newer data.
eligible=true
staged,committed={},nil
local q2=buffer(212)
local old_lease
local original_lease=q2.lease_pending
q2.lease_pending=function(self,batch)
    local lease,why=original_lease(self,batch)
    old_lease=lease
    return lease,why
end
start(q2,44)
send_all()
assert(mark and old_lease.pause())
local replacement=assert(q2:lease_pending(id))
local late=mark
mark=nil
late({assignment_id=assignment,id=id,sha256=committed.sha256,stage='protected'})
assert(results[8][2]=='interrupted' and count(q2)==count_expected and replacement.current())
print('GSA_MTA_RAIN_ASYNC_TRANSFER_PASS checked custody and campaign acknowledgement before release')
