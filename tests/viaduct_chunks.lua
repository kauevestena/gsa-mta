local root=assert(arg[1])
for _,name in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_pending','viaduct_chunks'}) do dofile(root..'/core/'..name..'.lua') end
local J,C,B=GSA.codec,GSA.viaduct_chunks,GSA.viaduct_pending

-- Deterministic integrity witness, not a substitute for the native SHA-256
-- supplied by the future durable writer.
local function hash(bytes)
    local n=0
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end
local buffer,sample=B.new(),GSA.viaduct_returns.sampler()
for tick=116,118 do
    local s=assert(GSA.viaduct_capture.record(tick,'kombi',{500680,7401200,100},0,0,tick~=117,false,sample))
    s.truth_enu={1,2,3}
    assert(buffer:append(s,0,2,10,false))
end
local raw=buffer:pending_snapshot()
local count,_,units=buffer:counts()
local id,assignment='batch-a','career-7-viaduct-2'
local lease=assert(buffer:lease_pending(id))
assert(select(2,C.prepare(lease,'bad/id',hash))=='invalid_lease')
assert(select(2,C.prepare(lease,assignment,hash,512))=='invalid_chunk_size')
local function finish(worker,limit,cap)
    local chunks,progress={},0
    assert(worker.step(0)=='invalid_budget')
    while true do
        local status,row=worker.step(limit)
        if status=='chunk' then
            assert(row.ordinal==#chunks+1 and #row.bytes>0 and #row.bytes<=cap and row.sha256==hash(row.bytes))
            chunks[#chunks+1]=row.bytes
        elseif status=='progress' then
            progress=progress+1
        else
            assert(status=='complete' and worker.step(limit)=='closed',status)
            assert(row.manifest.kind=='gsa-mta-hist07-chunks/1' and row.manifest.id==id
                and row.manifest.contract=='HIST-07' and #row.manifest.chunks==#chunks)
            local bytes=table.concat(chunks)
            assert(row.manifest.total_bytes==#bytes and row.sha256==hash(J.encode(row.manifest)))
            for i,bytes_part in ipairs(chunks) do
                assert(row.manifest.chunks[i].bytes==#bytes_part and row.manifest.chunks[i].sha256==hash(bytes_part))
            end
            return bytes,row,progress,#chunks
        end
    end
end
local bytes,manifest,steps,chunks=finish(assert(C.prepare(lease,assignment,hash,1024)),7,1024)
local expected={schema_version=1,assignment_id=assignment,contract='HIST-07',id=id,
    lidar_slices=raw,return_count=count,storage_units=units}
assert(bytes==J.encode(expected) and steps>0 and chunks>2)
assert(C.check_manifest(manifest,assignment,hash)
    and not C.check_manifest(manifest,'another-episode',hash))
local corrupted=J.decode(J.encode(manifest))
corrupted.manifest.chunks[2].bytes=corrupted.manifest.chunks[2].bytes+1
corrupted.sha256=hash(J.encode(corrupted.manifest))
assert(not C.check_manifest(corrupted,assignment,hash))
local wrong=J.decode(J.encode(manifest))
wrong.manifest.contract='HIST-06'
wrong.sha256=hash(J.encode(wrong.manifest))
assert(not C.check_manifest(wrong,assignment,hash))
local extras=J.decode(J.encode(manifest))
extras.manifest.chunks[1].truth='not an evidence field'
extras.sha256=hash(J.encode(extras.manifest))
assert(not C.check_manifest(extras,assignment,hash))
local decoded=J.decode(bytes)
assert(not decoded.lidar_slices[2].rack_calibrated and decoded.lidar_slices[2].truth_enu==nil
    and decoded.lidar_slices[2].tunnel_ranges==nil)
local wide=finish(assert(C.prepare(lease,assignment,hash)),256,C.max_chunk_bytes)
assert(wide==bytes and buffer:counts()==count and lease.current())
local other,other_manifest=finish(assert(C.prepare(lease,'another-episode',hash,1024)),96,1024)
assert(other~=bytes and other_manifest.sha256~=manifest.sha256
    and J.decode(other).assignment_id=='another-episode')
local stalled=assert(C.prepare(lease,assignment,hash,1024))
local event=stalled.step(7)
assert((event=='progress' or event=='chunk') and lease.pause() and stalled.step(7)=='stale_lease' and stalled.step(7)=='closed')
assert(select(2,C.prepare(lease,assignment,hash))=='stale_lease')
local retry=assert(buffer:lease_pending(id))
local repeated,receipt=finish(assert(C.prepare(retry,assignment,hash,1024)),31,1024)
assert(repeated==bytes and receipt.sha256==manifest.sha256 and retry.current() and buffer:counts()==count)
assert(select(2,lease.release_verified())=='stale_lease')
-- A full-capacity synthetic load exercises the default writer bound.
-- Repeat one measured return per slice here for a volume test only.
local full=B.new()
for i=1,47 do
    local s=J.decode(J.encode(raw[1]))
    s.tick,s.time_s=150+i,(150+i)/60
    local sample_row=s.returns[1]
    s.returns={}
    for j=1,(i==47 and 896 or 1024) do s.returns[j]=sample_row end
    assert(full:append(s,0,48,10,false))
end
local full_lease=assert(full:lease_pending(id))
assert(full_lease.return_count==48000 and full_lease.storage_units==48)
local full_bytes,full_manifest,_,full_chunks=finish(assert(C.prepare(full_lease,assignment,hash)),256,C.max_chunk_bytes)
assert(full_chunks>100 and full_manifest.manifest.total_bytes==#full_bytes
    and full_bytes:sub(-53):find('"storage_units":48}',1,true)
    and full:counts()==48000 and full_lease.current())
print('GSA_MTA_VIADUCT_CHUNKS_PASS exact ordered bytes, assignment scope, stale cancellation and same-ID retry')
