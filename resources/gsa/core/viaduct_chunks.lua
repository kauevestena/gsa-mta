-- Prepares one server-owned HIST-07 lease for a later durable writer.
-- A prepared manifest is not a receipt, Office approval or storage release.
local C = {max_chunk_bytes=32768,max_rows_per_step=256}
GSA.viaduct_chunks = C
local J = assert(GSA.codec)
local kind, contract, max_chunks = 'gsa-mta-hist07-chunks/1', 'HIST-07', 2048

local function valid_id(id)
    return type(id)=='string' and #id>=1 and #id<=96 and id:match('^[%w_-]+$')~=nil
end

local function integer(n,lo,hi)
    return type(n)=='number' and n>=lo and n<=hi and n%1==0
end

local function digest(hash,bytes)
    local sha=hash(bytes)
    assert(type(sha)=='string' and #sha==64 and not sha:find('[^0-9a-f]'),'invalid digest')
    return sha
end

-- The stable assignment ID scopes custody to this career/episode even if
-- another assignment uses the same batch ID. Calendar time is recorded
-- separately by the writer: retrying the same lease cannot change these bytes.
function C.prepare(lease, assignment, hash, cap)
    if type(lease)~='table' or not valid_id(lease.id) or not valid_id(assignment)
            or type(hash)~='function' or type(lease.current)~='function'
            or type(lease.read_slice)~='function' then return nil,'invalid_lease' end
    local id, n, slices, units = lease.id,lease.return_count,lease.slice_count,lease.storage_units
    if not integer(n,1,48000) or not integer(slices,1,n) or units~=math.floor((n+999)/1000) then
        return nil,'invalid_lease'
    end
    if not lease.current() then return nil,'stale_lease' end
    cap=cap or C.max_chunk_bytes
    if not integer(cap,1024,C.max_chunk_bytes) then return nil,'invalid_chunk_size' end
    local read,current = lease.read_slice,lease.current
    local budget=0
    local worker=coroutine.create(function()
        local parts,used,observed,last={},0,0,0
        local manifest={kind=kind,contract=contract,assignment_id=assignment,id=id,total_bytes=0,chunks={}}
        local function flush()
            if used==0 then return end
            local bytes=table.concat(parts)
            local sha=digest(hash,bytes)
            local ordinal=#manifest.chunks+1
            assert(ordinal<=max_chunks,'viaduct batch exceeds chunk limit')
            manifest.total_bytes=manifest.total_bytes+used
            manifest.chunks[ordinal]={bytes=used,sha256=sha}
            parts,used={},0
            coroutine.yield('chunk',{ordinal=ordinal,bytes=bytes,sha256=sha})
        end
        local function emit(text)
            local offset=1
            while offset<=#text do
                local n=math.min(cap-used,#text-offset+1)
                parts[#parts+1]=text:sub(offset,offset+n-1)
                used,offset=used+n,offset+n
                if used==cap then flush() end
            end
        end
        local function step_row()
            budget=budget-1
            if budget<=0 then coroutine.yield('progress') end
        end
        emit('{"assignment_id":'..J.encode(assignment)..',"contract":"HIST-07","id":'..J.encode(id)..',"lidar_slices":[')
        for i=1,slices do
            local s=assert(read(i),'missing leased slice')
            assert(type(s.returns)=='table' and integer(#s.returns,1,1024) and s.viaduct_ranges.corridor=='port_viaduct'
                and s.tunnel_ranges==nil and integer(s.tick,last+1,2^43-1),'invalid viaduct slice')
            observed,last=observed+#s.returns,s.tick
            assert(observed<=n,'too many leased returns')
            if i>1 then emit(',') end
            emit('{"mount":'..J.encode(s.mount)..',"profile_id":'..J.encode(s.profile_id)
                ..',"rack_calibrated":'..J.encode(s.rack_calibrated)..',"returns":[')
            step_row()
            for j,row in ipairs(s.returns) do
                if j>1 then emit(',') end
                emit(J.encode(row))
                step_row()
            end
            emit('],"tick":'..J.encode(s.tick)..',"time_s":'..J.encode(s.time_s)
                ..',"viaduct_ranges":'..J.encode(s.viaduct_ranges)..'}')
        end
        assert(observed==n,'wrong leased return count')
        emit('],"return_count":'..J.encode(n)..',"schema_version":1,"storage_units":'..J.encode(units)..'}')
        flush()
        return 'complete',{manifest=manifest,sha256=digest(hash,J.encode(manifest))}
    end)
    local closed=false
    return {
        step=function(limit)
            if closed then return 'closed' end
            if not integer(limit,1,C.max_rows_per_step) then return 'invalid_budget' end
            if not current() then closed=true; return 'stale_lease' end
            budget=limit
            local ok,event,body=coroutine.resume(worker)
            if not ok then closed=true; return 'failed' end
            if event=='complete' then closed=true end
            return event,body
        end,
    }
end
