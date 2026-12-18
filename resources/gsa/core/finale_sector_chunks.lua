-- Incremental canonical encoding for one server-owned HIST-11 lease.
-- These are preparation outputs, never durable or campaign receipts.
local F={max_chunk_bytes=32768,max_rows_per_step=256}
GSA.finale_sector_chunks=F
local J,Geometry=assert(GSA.codec),assert(GSA.finale_sector_geometry)
local contract,kind,max_chunks='HIST-11','gsa-mta-hist11-chunks/1',2048

local function whole(n,lo,hi)
    return type(n)=='number' and n>=lo and n<=hi and n%1==0
end

local function valid_id(id)
    return type(id)=='string' and #id>=1 and #id<=96 and id:match('^[%w_-]+$')~=nil
end

local function valid_sha(value)
    return type(value)=='string' and #value==64 and not value:find('[^0-9a-f]')
end

local function sha(hash,bytes)
    local value=hash(bytes)
    assert(valid_sha(value),'invalid digest')
    return value
end

-- Only use the buffer's detached read handle and the server's SHA-256.
-- Chunk events are provisional: do not dispatch writes before completion
-- seals the manifest. A later coordinator may replay with the same settings.
function F.prepare(lease,assignment,hash,cap)
    if type(lease)~='table' or not valid_id(lease.id) or not valid_id(assignment)
            or type(hash)~='function' or type(lease.current)~='function'
            or type(lease.read_slice)~='function' or type(lease.seal)~='function' then
        return nil,'invalid_lease'
    end
    local id,sector,n,count,units=lease.id,lease.sector,lease.return_count,lease.slice_count,lease.storage_units
    if type(sector)~='string' or not Geometry.anchors(sector) or not whole(n,1,48000)
            or not whole(count,1,48000) or units~=math.floor((n+999)/1000) then
        return nil,'invalid_lease'
    end
    local current,read,seal=lease.current,lease.read_slice,lease.seal
    if not current() then return nil,'stale_lease' end
    cap=cap or F.max_chunk_bytes
    if not whole(cap,1024,F.max_chunk_bytes) then return nil,'invalid_chunk_size' end
    local budget=0
    local worker=coroutine.create(function()
        local parts,used,seen,last,frames={},0,0,0,0
        local manifest={kind=kind,contract=contract,assignment_id=assignment,id=id,sector=sector,
            return_count=n,slice_count=count,storage_units=units,chunks={},total_bytes=0}
        local function flush()
            if used==0 then return end
            local ordinal=#manifest.chunks+1
            assert(ordinal<=max_chunks,'finale batch exceeds chunk limit')
            local bytes=table.concat(parts)
            local hash_value=sha(hash,bytes)
            manifest.chunks[ordinal]={bytes=used,sha256=hash_value}
            manifest.total_bytes=manifest.total_bytes+used
            parts,used={},0
            coroutine.yield('chunk',{ordinal=ordinal,bytes=bytes,sha256=hash_value})
        end
        local function emit(str)
            local offset=1
            while offset<=#str do
                local wrote=math.min(cap-used,#str-offset+1)
                parts[#parts+1]=str:sub(offset,offset+wrote-1)
                used,offset=used+wrote,offset+wrote
                if used==cap then flush() end
            end
        end
        local function row()
            budget=budget-1
            if budget<=0 then coroutine.yield('progress') end
        end
        -- Sorted keys match Codec.encode without gathering the whole batch.
        emit('{"assignment_id":'..J.encode(assignment)..',"contract":'..J.encode(contract)
            ..',"id":'..J.encode(id)..',"return_count":'..J.encode(n)..',"schema_version":1,"sector":'
            ..J.encode(sector)..',"slice_count":'..J.encode(count)..',"slices":[')
        for i=1,count do
            local s=assert(read(i),'missing leased slice')
            assert(type(s.finale_ranges)=='table' and s.finale_ranges.corridor==sector
                and whole(s.tick,last+1,2^43-1) and type(s.returns)=='table'
                and whole(#s.returns,s.pavement_frame and 0 or 1,1024),'invalid finale slice')
            seen,last=seen+#s.returns,s.tick
            if s.pavement_frame then frames=frames+1 end
            assert(seen<=n,'too many leased returns')
            if i>1 then emit(',') end
            emit('{"finale_ranges":'..J.encode(s.finale_ranges)..',"mount":'..J.encode(s.mount))
            if s.pavement_frame then emit(',"pavement_frame":'..J.encode(s.pavement_frame)) end
            emit(',"profile_id":'..J.encode(s.profile_id)..',"rack_calibrated":'
                ..J.encode(s.rack_calibrated)..',"returns":[')
            row()
            for j,r in ipairs(s.returns) do
                if j>1 then emit(',') end
                emit(J.encode(r))
                row()
            end
            emit('],"tick":'..J.encode(s.tick)..',"time_s":'..J.encode(s.time_s)..'}')
        end
        assert(seen==n,'wrong leased return count')
        emit('],"storage_units":'..J.encode(units)..'}')
        flush()
        manifest.frame_count=frames
        return 'complete',{manifest=manifest,sha256=sha(hash,J.encode(manifest))}
    end)
    local closed=false
    return {
        step=function(limit)
            if closed then return 'closed' end
            if not whole(limit,1,F.max_rows_per_step) then return 'invalid_budget' end
            if not current() then closed=true; return 'stale_lease' end
            budget=limit
            local ok,event,body=coroutine.resume(worker)
            if not ok then closed=true; return 'failed' end
            if not current() then closed=true; return 'stale_lease' end
            if event=='complete' then
                closed=true
                if not seal(body.sha256) then return 'seal_mismatch' end
            end
            return event,body
        end,
    }
end

-- Bind an ordered second pass to the trusted assignment/lease identity
-- and its sealed digest. Verification is not durable storage or decoding.
function F.verifier(receipt, expected, hash)
    if type(receipt)~='table' or type(receipt.manifest)~='table' or type(expected)~='table'
            or type(hash)~='function' or not valid_sha(expected.sha256)
            or expected.sha256~=receipt.sha256 then return nil,'wrong_digest' end
    local m=receipt.manifest
    if m.kind~=kind or m.contract~=contract or not valid_id(m.assignment_id) or not valid_id(m.id)
            or type(m.sector)~='string' or not Geometry.anchors(m.sector)
            or m.id~=expected.id or m.assignment_id~=expected.assignment_id or m.sector~=expected.sector
            or m.return_count~=expected.return_count or m.slice_count~=expected.slice_count
            or m.storage_units~=expected.storage_units then return nil,'wrong_identity' end
    if not whole(m.return_count,1,48000) or not whole(m.slice_count,1,48000)
            or not whole(m.frame_count,0,m.slice_count) or m.return_count+m.frame_count<m.slice_count
            or m.storage_units~=math.floor((m.return_count+999)/1000)
            or type(m.chunks)~='table' or not whole(#m.chunks,1,max_chunks)
            or not whole(m.total_bytes,1,max_chunks*F.max_chunk_bytes) then return nil,'invalid_manifest' end
    local fields=0
    for _ in pairs(m) do
        fields=fields+1
        if fields>11 then return nil,'invalid_manifest' end
    end
    if fields~=11 then return nil,'invalid_manifest' end
    -- Snapshot only validated scalar records. Editing the supplied table
    -- after validation must not retarget the verifier onto other bytes.
    local rows,total,actual={},0,0
    local count=#m.chunks
    for i,row in pairs(m.chunks) do
        if not whole(i,1,count) or type(row)~='table'
                or not whole(row.bytes,1,F.max_chunk_bytes) or not valid_sha(row.sha256) then
            return nil,'invalid_manifest'
        end
        local entries=0
        for key in pairs(row) do
            if key~='bytes' and key~='sha256' then return nil,'invalid_manifest' end
            entries=entries+1
        end
        if entries~=2 then return nil,'invalid_manifest' end
        rows[i]={bytes=row.bytes,sha256=row.sha256}
        total,actual=total+row.bytes,actual+1
    end
    if total~=m.total_bytes or actual~=count then return nil,'invalid_manifest' end
    local manifest={kind=kind,contract=contract,assignment_id=m.assignment_id,id=m.id,sector=m.sector,
        return_count=m.return_count,slice_count=m.slice_count,storage_units=m.storage_units,
        frame_count=m.frame_count,chunks=rows,total_bytes=total}
    local ok,digest=pcall(function() return sha(hash,J.encode(manifest)) end)
    if not ok or digest~=expected.sha256 then return nil,'wrong_digest' end

    local closed,next_ordinal=false,1
    return {
        push=function(ordinal,bytes)
            if closed then return nil,'closed' end
            local row=rows[next_ordinal]
            if ordinal~=next_ordinal or not row or type(bytes)~='string' or #bytes~=row.bytes then
                closed=true
                return nil,'wrong_chunk'
            end
            local hashed,value=pcall(sha,hash,bytes)
            if not hashed or value~=row.sha256 then closed=true; return nil,'wrong_chunk' end
            next_ordinal=next_ordinal+1
            return true
        end,
        finish=function()
            if closed then return nil,'closed' end
            closed=true
            if next_ordinal~=count+1 then return nil,'incomplete' end
            return {assignment_id=manifest.assignment_id,id=manifest.id,sector=manifest.sector,
                sha256=digest,return_count=manifest.return_count,frame_count=manifest.frame_count,
                slice_count=manifest.slice_count,storage_units=manifest.storage_units}
        end,
    }
end
