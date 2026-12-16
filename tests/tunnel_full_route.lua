-- Synthetic 60 Hz traversal, asynchronous transfer and Office readback.
-- Transport and protection are replayed without a native client or database.
local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose',
    'tunnel_slice','tunnel_capture','tunnel_buffer','tunnel_chunks','tunnel_async_transfer','tunnel_surfaces','tunnel_returns','tunnel_custody',
    'tunnel_coverage','tunnel_vertical','tunnel_office'}) do dofile(root..'/core/'..m..'.lua') end
local N,C,R,Office=GSA.navigation,GSA.tunnel_capture,GSA.tunnel_returns,GSA.tunnel_office
local n=7401820
local q=math.sqrt(.5)
local mount={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,q,0,q},time_offset_s=0}
local rack={calibrated=true,physical=mount,estimate=mount}
local nav=N.new('tactical')
local sampler=R.sampler()
assert(N.update_gnss(nav,{time_s=0,position_enu_m={500656,n,100},sigma_m=.03,solution='rtk_fix'}))
local buffers={}
for i=1,5 do buffers[i]=GSA.tunnel_buffer.new() end
local counts={}
local total=0
for tick=1,120+4960+123 do
    local progress=math.max(0,math.min(4960,tick-120))
    local e=500656+progress/20
    local moving=tick>120 and tick<=5080
    assert(N.predict_imu(nav,{time_s=tick/60,specific_force_body_mps2={0,0,N.gravity_mps2},
        angular_rate_body_rps={0,0,0},dmi_speed_mps=moving and 3 or 0}))
    if nav.zupt_dwell_s>=2 then N.update_zupt(nav) end
    local slice=C.record(tick,'lidar-bench',{e,n,100},0,rack,nav,false,sampler)
    if slice then
        total=total+#slice.returns
        local i=e<500680 and 1 or (e<500740 and 2 or (e<500840 and 3 or (e<=500880 and 4 or 5)))
        assert(buffers[i]:append(slice,total-#slice.returns-buffers[i]:counts(),48)~=nil)
    end
end
local J,Chunks=GSA.codec,GSA.tunnel_chunks
-- The native preparation test uses genuine SHA-256. This pure replay's
-- compact hash stub exercises integrity and ordering without engine APIs.
local function offline_hash(bytes)
    local n,half=#bytes,math.floor(#bytes/2)
    return string.format('%016x%016x%016x%016x',n,bytes:byte(1),bytes:byte(half),bytes:byte(n))
end
local Transfer=GSA.tunnel_async_transfer
local names={'west-stop','west-road','center-road','east-road','east-stop'}
local staged,committed,protected,original_bytes={},{},{},{}
local queue,store={},{}
local function schedule(fn) queue[#queue+1]=fn end
function store.stage(id,chunk,done)
    schedule(function()
        local rows=staged[id] or {}
        staged[id]=rows
        local previous=rows[chunk.ordinal]
        assert(not previous or previous.bytes==chunk.bytes,'same ID retry must keep raw chunk bytes')
        rows[chunk.ordinal]=chunk
        done(true)
    end)
end
function store.commit(receipt,clock,valid,done)
    schedule(function()
        assert(clock>=0 and valid() and Chunks.check_manifest(receipt,offline_hash))
        local id=receipt.manifest.id
        assert(#staged[id]==#receipt.manifest.chunks)
        for index,chunk in ipairs(staged[id]) do
            assert(Chunks.check_chunk(receipt.manifest,index,chunk.bytes,offline_hash))
        end
        assert(not committed[id] or committed[id].sha256==receipt.sha256)
        committed[id]=receipt
        done(true,receipt)
    end)
end
local function transfer(i,allow_protection)
    local id=names[i]
    local result,reason
    Transfer.start(buffers[i],store,offline_hash,id,100+i,schedule,function() return true end,
        function(batch_id,digest,done)
            schedule(function()
                assert(batch_id==id and committed[id].sha256==digest)
                if allow_protection then protected[id]=digest end
                done(allow_protection)
            end)
        end,function(ok,detail)
            assert(result==nil,'one result per transfer')
            result,reason=ok,detail
        end)
    local cursor=1
    while cursor<=#queue do
        assert(cursor<10000,'bounded mock engine tick budget')
        queue[cursor]()
        cursor=cursor+1
    end
    queue={}
    return result,reason
end
for i,id in ipairs(names) do
    local n,storage=buffers[i]:counts()
    counts[i]=n
    original_bytes[id]=J.encode({id=id,contract='HIST-06',schema_version=1,return_count=n,
        lidar_slices=buffers[i]:pending_snapshot(),storage_units=storage})
    local ok,detail=transfer(i,i~=2)
    if i==2 then
        assert(ok==false and detail=='campaign_unverified' and buffers[i]:counts()==n)
        assert(committed[id] and not protected[id],'durable bytes alone must not reach the Office')
    else
        assert(ok and detail.id==id and buffers[i]:counts()==0)
    end
end
local function review(skip)
    local snapshot={machine_protected_batch_ids={},manifest_batch_ids={},artifacts={}}
    for i,id in ipairs(names) do
        local receipt=assert(committed[id])
        assert(receipt.manifest.id==id and Chunks.check_manifest(receipt,offline_hash))
        snapshot.manifest_batch_ids[#snapshot.manifest_batch_ids+1]=id
        local rows={}
        for index,chunk in ipairs(staged[id]) do
            assert(Chunks.check_chunk(receipt.manifest,index,chunk.bytes,offline_hash))
            rows[index]=chunk.bytes
        end
        local joined=table.concat(rows)
        assert(joined==original_bytes[id],'transfer altered canonical raw packets')
        local raw=J.decode(joined)
        assert(raw.id==id,'fixture must never relabel a protected batch')
        if i~=skip and protected[id]==receipt.sha256 then
            snapshot.machine_protected_batch_ids[#snapshot.machine_protected_batch_ids+1]=id
            raw.stage='protected'
        else
            raw.stage='offloading'
        end
        snapshot.artifacts[#snapshot.artifacts+1]=raw
    end
    return Office.review_recorded(snapshot)
end
assert(total > 60000 and total < 65000 and total < 160000)
for i=1,5 do assert(counts[i]>0 and counts[i]<48000,'fixture batches fit the original capture limits') end
local unacknowledged=review(0)
assert(not unacknowledged.passes_checks and unacknowledged.custody.portal_stops_passed
    and not unacknowledged.coverage.coverage_passed
    and unacknowledged.coverage.recollection_areas['tunnel_road:c_0_0'])
local original_digest=committed['west-road'].sha256
local retried,result=transfer(2,true)
assert(retried and result.sha256==original_digest and buffers[2]:counts()==0)
local accepted=review(0)
assert(accepted.passes_checks and accepted.coverage.coverage_fraction==1 and accepted.coverage.mean_density_pts_per_m2>25)
assert(accepted.vertical.absolute_passed and accepted.vertical.relative_passed and accepted.custody.portal_stops_passed)
local pending_road=review(2)
assert(not pending_road.passes_checks and pending_road.custody.portal_stops_passed
    and pending_road.coverage.coverage_fraction<.8 and not pending_road.coverage.coverage_passed
    and pending_road.coverage.recollection_areas['tunnel_road:c_0_0'])
local pending_stop=review(5)
assert(not pending_stop.passes_checks and pending_stop.coverage.coverage_fraction==1
    and pending_stop.vertical.absolute_passed and pending_stop.vertical.relative_passed
    and not pending_stop.custody.portal_stops_passed and #pending_stop.custody.distinct_zupt_portals==1
    and pending_stop.custody.distinct_zupt_portals[1]==0)
print('GSA_MTA_TUNNEL_TRANSFER_OFFICE_PASS')
print(string.format("PASS HIST-06 full recorded replay: %d returns, %.3f m^-2, road and portal failures independent",
    total,accepted.coverage.mean_density_pts_per_m2))
