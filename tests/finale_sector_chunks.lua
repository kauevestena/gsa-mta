local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','finale_sector_geometry',
    'finale_sector_range','finale_sector_slice','finale_sector_field','finale_sector_pending','finale_sector_chunks'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J,G,R,B=GSA.codec,GSA.finale_sector_geometry,GSA.finale_sector_range,GSA.finale_sector_pending
local old,port='final_sector_old_center','final_sector_port'
local a,b=G.anchors(old),G.anchors(port)
local state={contract='HIST-11',area='sao_datum_final_corridors',product='pavement_profile',
    mode='van',state='collecting',speed_m_s=-.5,now_s=30,expires_s=30,
    first_slice_corridor=port,pending_lidar_returns=9999}
local cap={protected_returns=0,free_storage=10,autonomy_s=10,crew_fled=false}
local function packet(tick,sector,camera)
    local at=G.anchors(sector).start
    local time=tick/60
    return {tick=tick,time_s=time,profile_id='lidar-l6',rack_calibrated=true,
        finale_ranges=R.observe(sector,at,0,tick),
        mount={lever_arm_body_m={0,0,2.4},sensor_to_body_xyzw={0,math.sqrt(.5),0,math.sqrt(.5)},time_offset_s=0},
        returns=camera and {} or {{azimuth_rad=0,elevation_rad=0,range_m=2,intensity=.25,number=1,total=1,rain=false}},
        pavement_frame=camera and {sample_id='final_camera_'..string.format('%.0f',tick),timestamp_s=time,
            camera_slot_id='van_pavement_down',strip_index=0,chainage_m=0,transverse_offset_m=0,
            estimated_elevation_m=100.06,rut_mm=0,lens_obstruction=0,occluded=false} or nil}
end
local C=GSA.finale_sector_chunks
-- Native MTA uses its own SHA-256. Standalone Lua uses a deterministic
-- witness for comparing bytes and walking the same manifest/retry logic.
local function hash_bytes(bytes)
    if hash then return hash('sha256',bytes):lower() end
    local n=0
    for i=1,#bytes do n=(n*31+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',n),8)
end

local function finish(worker,limit,cap)
    local chunks,progress={},0
    for _=1,150000 do
        local event,value=worker.step(limit)
        if event=='chunk' then
            assert(value.ordinal==#chunks+1 and #value.bytes>0 and #value.bytes<=cap)
            assert(value.sha256==hash_bytes(value.bytes))
            chunks[#chunks+1]=value
        elseif event=='progress' then
            progress=progress+1
        elseif event=='complete' then
            local m=value.manifest
            assert(worker.step(limit)=='closed' and #m.chunks==#chunks)
            local parts={}
            for i,c in ipairs(chunks) do
                assert(m.chunks[i].sha256==c.sha256 and m.chunks[i].bytes==#c.bytes)
                parts[i]=c.bytes
            end
            local bytes=table.concat(parts)
            assert(m.total_bytes==#bytes and value.sha256==hash_bytes(J.encode(m)))
            return bytes,value,progress,chunks
        else return nil,event end
    end
    error('encoding made no bounded progress')
end

local id,assignment='offload-1','career-1-finale'
local p=B.new()
assert(p:append(packet(15,old,true),cap)==0)
assert(select(2,p:lease_pending(id,state,a.upload))=='empty')
local lidar=packet(16,old,false)
lidar.rack_calibrated=false -- protected bytes must preserve the actual rack status
for i=2,64 do
    lidar.returns[i]=packet(16,old,false).returns[1]
    lidar.returns[i].range_m=2+i/128
end
assert(p:append(lidar,cap)==1)
local lease=assert(p:lease_pending(id,state,a.upload))
local expected={assignment_id=assignment,contract='HIST-11',id=id,sector=old,schema_version=1,
    return_count=64,slice_count=2,storage_units=1,slices={lease.read_slice(1),lease.read_slice(2)}}
assert(select(2,C.prepare(lease,assignment,hash_bytes,512))=='invalid_chunk_size')
assert(select(2,C.prepare(lease,'bad/id',hash_bytes))=='invalid_lease')
local paused=assert(C.prepare(lease,assignment,hash_bytes,1024))
assert(paused.step(0)=='invalid_budget' and paused.step(1)=='progress')
assert(lease.cancel_unwritten() and paused.step(1)=='stale_lease' and paused.step(1)=='closed')
lease=assert(p:lease_pending(id,state,a.upload))
local worker=assert(C.prepare(lease,assignment,hash_bytes,1024))
local bytes,receipt,progress,parts=finish(worker,3,1024)
assert(bytes==J.encode(expected) and progress>=20 and #receipt.manifest.chunks>=7)
assert(receipt.manifest.frame_count==1 and receipt.manifest.return_count==64
    and receipt.manifest.sector==old and receipt.manifest.storage_units==1)
assert(p:status().frame_count==1 and p:status().return_count==64)
assert(lease.current() and not lease.cancel_unwritten() and not lease.seal(string.rep('0',64)))
assert(lease.pause())
lease=assert(p:lease_pending(id,state,a.upload))
local repeated,retry=finish(assert(C.prepare(lease,assignment,hash_bytes,1024)),11,1024)
assert(repeated==bytes and retry.sha256==receipt.sha256)
assert(select(2,finish(assert(C.prepare(lease,'career-2-finale',hash_bytes,1024)),37,1024))=='seal_mismatch')
assert(p:status().return_count==64 and lease.current())
local other=B.new()
assert(other:append(packet(15,port,true),cap)==0 and other:append(packet(16,port,false),cap)==1)
local other_bytes,other_receipt=finish(assert(C.prepare(assert(other:lease_pending(id,state,b.upload)),
    assignment,hash_bytes)),C.max_rows_per_step,C.max_chunk_bytes)
assert(other_receipt.sha256~=receipt.sha256 and J.decode(other_bytes).sector==port)

-- Re-read the encoded package without implying that any bytes are durable
-- or that the career/reference store committed a receipt.
local function copy(item) return J.decode(J.encode(item)) end
local identity={id=id,assignment_id=assignment,sector=old,return_count=64,
    slice_count=2,storage_units=1,sha256=receipt.sha256}
local verify=assert(C.verifier(receipt,identity,hash_bytes))
for _,p in ipairs(parts) do assert(verify.push(p.ordinal,p.bytes)) end
local verified=assert(verify.finish())
assert(verified.id==id and verified.sha256==identity.sha256 and verified.frame_count==1)
assert(verified.durable==nil and verified.protected==nil and verify.finish()==nil)
assert(p:status().return_count==64 and lease.current())

for k,v in pairs({id='new-batch',assignment_id='foreign',sector=port,return_count=65,
        slice_count=3,storage_units=2,sha256=string.rep('0',64)}) do
    local wrong=copy(identity); wrong[k]=v
    assert(not C.verifier(receipt,wrong,hash_bytes))
end
local malformed=copy(receipt)
malformed.manifest.chunks[1].sha256=string.rep('0',64)
assert(select(2,C.verifier(malformed,identity,hash_bytes))=='wrong_digest')
for _,edit in ipairs({
    function(m) m.extra='ignored?' end,
    function(m) m.chunks[1].extra='ignored?' end,
    function(m) m.chunks.banner=m.chunks[1] end,
    function(m) m.total_bytes=m.total_bytes+1 end,
    function(m) m.frame_count=3 end,
}) do
    malformed=copy(receipt); edit(malformed.manifest)
    assert(select(2,C.verifier(malformed,identity,hash_bytes))=='invalid_manifest')
end
malformed=copy(receipt)
verify=assert(C.verifier(malformed,identity,hash_bytes))
malformed.manifest.chunks[1].sha256=string.rep('0',64)
malformed.manifest.id='retarget'
for _,p in ipairs(parts) do assert(verify.push(p.ordinal,p.bytes)) end
assert(verify.finish().id==id)
verify=assert(C.verifier(receipt,identity,hash_bytes))
assert(verify.push(1,parts[1].bytes))
assert(select(2,verify.finish())=='incomplete' and not verify.push(2,parts[2].bytes))
verify=assert(C.verifier(receipt,identity,hash_bytes))
assert(select(2,verify.push(2,parts[2].bytes))=='wrong_chunk' and not verify.push(1,parts[1].bytes))
verify=assert(C.verifier(receipt,identity,hash_bytes))
local tampered='!'..parts[1].bytes:sub(2)
assert(#tampered==#parts[1].bytes and select(2,verify.push(1,tampered))=='wrong_chunk')
assert(not verify.finish() and p:status().return_count==64)
print('GSA_MTA_FINALE_CHUNK_VERIFICATION_PASS exact identity, ordered bytes, complete-only verification')

-- Full onboard limit without constructing a single full-size slice.
local full=B.new()
local row=lidar.returns[1]
for i=1,47 do
    local s=packet(60+i,old,false)
    for j=1,(i==47 and 896 or 1024) do s.returns[j]=row end
    assert(full:append(s,{protected_returns=0,free_storage=48,autonomy_s=10,crew_fled=false}))
end
local full_lease=assert(full:lease_pending(id,state,a.upload))
local full_bytes,full_receipt=finish(assert(C.prepare(full_lease,assignment,hash_bytes)),256,C.max_chunk_bytes)
assert(#full_bytes>4000000 and full_receipt.manifest.total_bytes==#full_bytes
    and full_receipt.manifest.return_count==48000 and full_receipt.manifest.storage_units==48
    and full:status().return_count==48000 and full_lease.current())
print('GSA_MTA_FINALE_CHUNKS_PASS canonical raw and camera bytes, same-ID retry, bounded full batch')

dofile(root..'/core/finale_campaign_receipt.lua')
dofile(root..'/core/finale_office_decoder.lua')
local Decoder=GSA.finale_office_decoder
local function decode(input,shape,step_bytes,feed_bytes)
    local reader=assert(Decoder.new(shape,hash_bytes))
    assert(reader.step(0)=='invalid_budget' and not reader.feed(input))
    local offset,results,slices=1,{},0
    while true do
        local event,body,spent=reader.step(step_bytes)
        if spent then assert(spent<=step_bytes) end
        if event=='input' then
            if offset>#input then assert(reader.feed())
            else
                assert(reader.feed(input:sub(offset,offset+feed_bytes-1)))
                offset=offset+feed_bytes
            end
        elseif event=='slice' then
            slices=slices+1
            if slices<=2 then results[#results+1]=body end
        elseif event=='complete' or event=='invalid' then
            assert(reader.step(step_bytes)=='closed' and not reader.feed('ignored'))
            return event,body,results,slices
        else assert(event=='progress',event) end
    end
end
local event,done,decoded=decode(bytes,identity,17,11)
assert(event=='complete' and done.frame_count==1 and done.return_count==64 and done.slice_count==2
    and done.sha256==identity.sha256 and done.durable==nil and done.protected==nil
    and J.encode(decoded)==J.encode(expected.slices) and not decoded[2].rack_calibrated)
local retained=GSA.finale_sector_slice.reconstruct(decoded[1],old)
assert(retained.pavement_frame.sample_id=='final_camera_15' and #retained.samples==0)
for _,bad in ipairs({
    bytes:sub(1,-2),bytes..' ',other_bytes,
    (bytes:gsub('"range_m":2,','"range_m":9,',1)),
    (bytes:gsub('"tick":16','"tick":15',1)),
    (bytes:gsub('"final_camera_15"','"other_camera"',1)),
    (bytes:gsub('"return_count":64','"return_count":63',1)),
    (bytes:gsub('"intensity":0.25','"intensity":0.250',1)),
}) do
    assert(decode(bad,identity,93,31)=='invalid')
end
local big=copy(identity)
big.return_count,big.storage_units,big.slice_count,big.sha256=48000,48,47,full_receipt.sha256
local full_event,complete,_,slices=decode(full_bytes,big,4096,32768)
assert(full_event=='complete' and complete.return_count==48000 and complete.frame_count==0 and slices==47)
print('GSA_MTA_FINALE_OFFICE_DECODE_PASS mixed captures, strict boundaries, 48000 returns')

dofile(root..'/core/finale_office_replay.lua')
local Office=GSA.finale_office_replay
local function replay_package(wire,shape,fault)
    local steps,offset,chunk,current,eof={},1,1,true,false
    local calls,batch,reason=0,nil,nil
    local stream={current=function() return current end,read_next=function(reply)
        steps[#steps+1]=function()
            if offset>#wire then
                if fault=='before_completion' then current=false end
                eof=true
                return reply({complete=true})
            end
            local n=chunk
            if n==2 and fault=='out_of_order' then n=3 end
            local bytes=wire:sub(offset,offset+63)
            offset,chunk=offset+#bytes,chunk+1
            reply({ordinal=n,bytes=bytes})
            if fault=='duplicate_callback' then reply({ordinal=n,bytes=bytes}) end
        end
    end}
    Office.start(stream,shape,hash_bytes,function(step) steps[#steps+1]=step end,function(x,why)
        calls,batch,reason=calls+1,x,why
    end)
    assert(calls==0)
    for i=1,10000 do
        local run=steps[i]
        if not run then break end
        run()
        if fault=='after_completion_receipt' and eof then
            -- The next timer may have decoded all slices but must never
            -- report them if the user's selection changed at the end.
            current=false
        end
    end
    assert(calls==1)
    return batch,reason
end
local mapped=assert(replay_package(bytes,identity,'duplicate_callback'))
assert(mapped.id==identity.id and mapped.sha256==identity.sha256 and mapped.sector==old and #mapped.slices==2)
assert(mapped.slices[1].pavement_frame.sample_id=='final_camera_15'
    and not mapped.slices[1].rack_needs_calibration and #mapped.slices[1].samples==0)
assert(mapped.slices[2].rack_needs_calibration and #mapped.slices[2].samples==0)
local other_identity=copy(identity)
other_identity.sector,other_identity.return_count,other_identity.sha256=port,1,other_receipt.sha256
local other_mapped=assert(replay_package(other_bytes,other_identity))
local points=other_mapped.slices[2].samples
assert(#points==1 and points[1].sample_id==tostring(16*1024)
    and points[1].physical_timestamp_seconds==16/60 and points[1].intensity==.25)
for fault,want in pairs({before_completion='selection_changed',
        after_completion_receipt='selection_changed',out_of_order='invalid_stream_chunk'}) do
    local absent,why=replay_package(bytes,identity,fault)
    assert(not absent and why==want,why)
end
print('GSA_MTA_FINALE_OFFICE_REPLAY_PASS delayed until sealed EOF, raw calibration and camera retained')
