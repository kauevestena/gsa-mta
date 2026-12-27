-- Prepares one server-owned HIST-08 lease for a later durable writer.
-- A prepared manifest is not a receipt, Office approval or storage release.
local C = {max_chunk_bytes=32768,max_rows_per_step=256}
GSA.rain_chunks = C
local J = assert(GSA.codec)
local Polar,Range,Field=assert(GSA.tunnel_slice),assert(GSA.rain_range_replay),assert(GSA.rain_field_reference)
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local kind, contract, max_chunks = 'gsa-mta-hist08-chunks/1', 'HIST-08', 2048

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
            assert(ordinal<=max_chunks,'Rain batch exceeds chunk limit')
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
        emit('{"assignment_id":'..J.encode(assignment)..',"contract":"HIST-08","id":'..J.encode(id)..',"slices":[')
        for i=1,slices do
            local row=assert(read(i),'missing leased slice')
            local s=assert(row.recorded,'missing recorded slice')
            assert(row.corridor=='waterfront_rain_avenue'
                and type(row.rack_needs_calibration)=='boolean'
                and s.rack_calibrated==not row.rack_needs_calibration
                and s.profile_id=='lidar-l5' and integer(s.tick,last+1,2^43-1)
                and s.time_s==s.tick/60 and Polar.valid_mount(s.mount)
                and Polar.valid_return_array(s.returns,1,1024)
                and pcall(Range.solve,s.rain_ranges,s.time_s),'invalid Rain slice')
            observed,last=observed+#s.returns,s.tick
            assert(observed<=n,'too many leased returns')
            if i>1 then emit(',') end
            emit('{"corridor":'..J.encode(row.corridor)..',"rack_needs_calibration":'..J.encode(row.rack_needs_calibration)
                ..',"recorded":{"mount":'..J.encode(s.mount)..',"profile_id":'..J.encode(s.profile_id)
                ..',"rack_calibrated":'..J.encode(s.rack_calibrated)..',"rain_ranges":'..J.encode(s.rain_ranges)
                ..',"returns":[')
            step_row()
            for j,r in ipairs(s.returns) do
                assert(Polar.valid_measurement(r) and finite(r.azimuth_rad) and finite(r.elevation_rad)
                    and Field.keep_measured_range(r.range_m),'invalid Rain return')
                if j>1 then emit(',') end
                emit(J.encode(r))
                step_row()
            end
            emit('],"tick":'..J.encode(s.tick)..',"time_s":'..J.encode(s.time_s)..'}}')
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

function C.check_manifest(receipt, assignment, hash)
    if type(receipt)~='table' or type(receipt.manifest)~='table' or not valid_id(assignment)
            or type(hash)~='function' then return false end
    local m=receipt.manifest
    if m.kind~=kind or m.contract~=contract or m.assignment_id~=assignment or not valid_id(m.id)
            or type(m.chunks)~='table' or not integer(#m.chunks,1,max_chunks)
            or not integer(m.total_bytes,1,max_chunks*C.max_chunk_bytes) then return false end
    local actual,total=0,0
    for i,row in pairs(m.chunks) do
        if not integer(i,1,#m.chunks) or type(row)~='table' or not integer(row.bytes,1,C.max_chunk_bytes)
                or type(row.sha256)~='string' or #row.sha256~=64 or row.sha256:find('[^0-9a-f]') then
            return false
        end
        local fields=0
        for k in pairs(row) do
            if k~='bytes' and k~='sha256' then return false end
            fields=fields+1
        end
        if fields~=2 then return false end
        actual,total=actual+1,total+row.bytes
    end
    local fields=0
    for _ in pairs(m) do fields=fields+1 end
    if fields~=6 or actual~=#m.chunks or total~=m.total_bytes then return false end
    local ok,sha=pcall(function() return digest(hash,J.encode(m)) end)
    return ok and sha==receipt.sha256
end

function C.chunk_ordinal(i)
    return integer(i,1,max_chunks)
end
