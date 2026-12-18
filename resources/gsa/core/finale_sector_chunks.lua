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

local function sha(hash,bytes)
    local value=hash(bytes)
    assert(type(value)=='string' and #value==64 and not value:find('[^0-9a-f]'),'invalid digest')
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
