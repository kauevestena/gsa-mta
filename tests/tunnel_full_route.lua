-- Synthetic 60 Hz traversal and inspected-batch boundary. This is not a
-- playable client, persistence, or a test of the engine's vehicle dynamics.
local root=assert(arg[1])
for _,m in ipairs({'codec','science','calibration','lidar','navigation','tunnel_pose',
    'tunnel_slice','tunnel_capture','tunnel_buffer','tunnel_chunks','tunnel_surfaces','tunnel_returns','tunnel_custody',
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
local batches, counts={},{}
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
for i=1,5 do
    local n,storage,slice_count=buffers[i]:counts()
    counts[i]=n
    local original=buffers[i]:pending_snapshot()
    local id='route-'..i
    local prepare=Chunks.prepare(id,n,slice_count,function(j) return original[j] end,offline_hash)
    local data,receipt={},nil
    while not receipt do
        local kind,item=prepare.step(128)
        if kind=='chunk' then
            data[item.ordinal]=item.bytes
        elseif kind=='complete' then
            receipt=item
        else
            assert(kind=='progress')
        end
    end
    assert(Chunks.check_manifest(receipt,offline_hash))
    for index,bytes in ipairs(data) do assert(Chunks.check_chunk(receipt.manifest,index,bytes,offline_hash)) end
    local joined=table.concat(data)
    assert(joined==J.encode({id=id,contract='HIST-06',schema_version=1,return_count=n,
        lidar_slices=original,storage_units=storage}),'chunking altered canonical raw packets')
    batches[i]=J.decode(joined).lidar_slices
end
local function review(skip)
    local snapshot={machine_protected_batch_ids={},manifest_batch_ids={},artifacts={}}
    for i,name in ipairs({'west-stop','west-road','center-road','east-road','east-stop'}) do
        table.insert(snapshot.machine_protected_batch_ids,name)
        table.insert(snapshot.manifest_batch_ids,name)
        table.insert(snapshot.artifacts,{id=name,contract='HIST-06',
           stage=skip==i and 'offloading' or 'protected',lidar_slices=batches[i]})
    end
    return Office.review_recorded(snapshot)
end
assert(total > 60000 and total < 65000 and total < 160000)
for i=1,5 do assert(counts[i]>0 and counts[i]<48000,'fixture batches fit the original capture limits') end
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
print(string.format("PASS HIST-06 full recorded replay: %d returns, %.3f m^-2, road and portal failures independent",
    total,accepted.coverage.mean_density_pts_per_m2))
