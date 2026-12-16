-- Incremental preparation of the exact existing HIST-06 raw artifact JSON.
-- Chunk checksums bind byte count and order, not campaign or Office status.
local M={max_chunk_bytes=32768,max_units_per_step=256}
GSA.tunnel_chunks=M
local J=GSA.codec
local kind='gsa-mta-hist06-chunks/1'
local max_chunks=1024

local function integer(n,lo,hi)
    return type(n)=='number' and n>=lo and n<=hi and n%1==0
end
local function digest(hash,bytes)
    local x=hash(bytes)
    assert(type(x)=='string' and #x==64 and not x:find('[^0-9a-f]'),'invalid chunk digest')
    return x
end

-- read_slice yields one server-owned canonical buffer slice by ordinal.
-- The caller keeps its lease frozen while prepared chunks are written.
function M.prepare(id,count,slices,read_slice,hash,cap)
    assert(type(id)=='string' and #id>0 and #id<=96 and id:match('^[%w_-]+$'))
    assert(integer(count,1,48000) and integer(slices,1,count))
    assert(type(read_slice)=='function' and type(hash)=='function')
    cap=cap or M.max_chunk_bytes
    assert(integer(cap,1024,M.max_chunk_bytes))
    local budget=0
    local worker=coroutine.create(function()
        local parts,used,seen={},0,0
        local manifest={kind=kind,id=id,total_bytes=0,chunks={}}
        local function flush()
            if used==0 then return end
            local bytes=table.concat(parts)
            local sha=digest(hash,bytes)
            local i=#manifest.chunks+1
            assert(i<=max_chunks,'raw batch too large for chunk manifest')
            manifest.total_bytes=manifest.total_bytes+used
            manifest.chunks[i]={bytes=used,sha256=sha}
            parts,used={},0
            coroutine.yield('chunk',{ordinal=i,bytes=bytes,sha256=sha})
        end
        local function emit(value)
            while #value>0 do
                local n=math.min(#value,cap-used)
                parts[#parts+1]=value:sub(1,n)
                used=used+n
                value=value:sub(n+1)
                if used==cap then flush() end
            end
        end
        local function unit()
            budget=budget-1
            if budget<=0 then coroutine.yield('progress') end
        end

        emit('{"contract":"HIST-06","id":'..J.encode(id)..',"lidar_slices":[')
        for i=1,slices do
            local s=assert(read_slice(i),'missing raw slice')
            assert(type(s.returns)=='table' and integer(#s.returns,1,1024),'invalid raw slice')
            seen=seen+#s.returns
            assert(seen<=count,'raw return count overflow')
            if i>1 then emit(',') end
            emit('{"mount":'..J.encode(s.mount)..',"profile_id":'..J.encode(s.profile_id)
                ..',"rack_calibrated":'..J.encode(s.rack_calibrated)..',"returns":[')
            unit()
            for j,r in ipairs(s.returns) do
                if j>1 then emit(',') end
                emit(J.encode(r))
                unit()
            end
            emit('],"tick":'..J.encode(s.tick)..',"time_s":'..J.encode(s.time_s)
                ..',"tunnel_ranges":'..J.encode(s.tunnel_ranges)..'}')
        end
        assert(seen==count,'wrong raw return count')
        emit('],"return_count":'..J.encode(count)..',"schema_version":1,"storage_units":'
            ..J.encode(math.floor((count+999)/1000))..'}')
        flush()
        return 'complete',{manifest=manifest,sha256=digest(hash,J.encode(manifest))}
    end)

    return {
        step=function(limit)
            assert(integer(limit,1,M.max_units_per_step),'invalid encoding budget')
            if coroutine.status(worker)=='dead' then return 'closed' end
            budget=limit
            local ok,event,body=coroutine.resume(worker)
            if not ok then return 'failed' end
            return event,body
        end
    }
end

function M.check_manifest(receipt,hash)
    if type(receipt)~='table' or type(receipt.manifest)~='table' then return false end
    local m=receipt.manifest
    if m.kind~=kind or type(m.id)~='string' or type(m.chunks)~='table'
        or not integer(#m.chunks,1,max_chunks) or not integer(m.total_bytes,1,64*1024*1024) then return false end
    local n=0
    for _,c in ipairs(m.chunks) do
        if type(c)~='table' or not integer(c.bytes,1,M.max_chunk_bytes)
            or type(c.sha256)~='string' or #c.sha256~=64 or c.sha256:find('[^0-9a-f]') then return false end
        n=n+c.bytes
    end
    if n~=m.total_bytes then return false end
    local ok,actual=pcall(function() return digest(hash,J.encode(m)) end)
    return ok and actual==receipt.sha256
end

function M.check_chunk(manifest,ordinal,bytes,hash)
    if type(manifest)~='table' or type(manifest.chunks)~='table'
        or not integer(ordinal,1,#manifest.chunks) then return false end
    local c=manifest.chunks[ordinal]
    if type(c)~='table' or type(bytes)~='string' or #bytes~=c.bytes then return false end
    local ok,actual=pcall(digest,hash,bytes)
    return ok and actual==c.sha256
end
