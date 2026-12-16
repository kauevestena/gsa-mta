-- HIST-06 transfer protocol, independent of installed map or account storage.
-- The calling server supplies unload eligibility and a store scoped to one
-- career. It never accepts a client claim, payment or mission approval.
local Transfer={}
GSA.tunnel_offload=Transfer
local J=GSA.codec
local contract='HIST-06'

local function valid_id(id)
    return type(id)=='string' and #id>0 and #id<=96 and not not id:match('^[%w_-]+$')
end

local function valid_clock(t)
    return type(t)=='number' and t==t and t>=0 and t<math.huge
end

local function digest_bytes(hash, bytes)
    local digest=hash(bytes)
    if type(digest)=='string' and #digest==64 and not digest:find('[^0-9a-f]') then return digest end
end

local function verify(row, stage, id, hash, bytes, digest)
    return type(row)=='table' and row.id==id and row.contract==contract and row.stage==stage
        and valid_clock(row.saved_at_s) and type(row.bytes)=='string'
        and (bytes==nil or row.bytes==bytes) and (digest==nil or row.sha256==digest)
        and row.sha256~=nil and digest_bytes(hash,row.bytes)==row.sha256
end

-- Store methods: read(id) -> true,data or true,nil (not found);
-- stage(row) must never replace an existing ID; commit(id,digest,time)
-- atomically promotes only the exact staged content. Readback, not the
-- write return value, decides whether it is safe to release pending data.
function Transfer.at_unload(buffer, store, hash, at_unload, mission_can_offload, id, calendar_time_s)
    if at_unload~=true then return nil,'not_at_unload' end
    if mission_can_offload~=true then return nil,'contract_inactive' end
    if not valid_id(id) or not valid_clock(calendar_time_s) then return nil,'invalid_transfer' end
    return buffer:protect_pending(id,function(slices,n,storage)
        local artifact={schema_version=1,id=id,contract=contract,storage_units=storage,
            return_count=n,lidar_slices=slices}
        local bytes=J.encode(artifact)
        local digest=digest_bytes(hash,bytes)
        if not digest then return nil,'hash_failed' end
        local ok,row=store.read(id)
        if not ok then return nil,'read_failed' end
        if row==nil then
            store.stage({id=id,contract=contract,stage='offloading',
                bytes=bytes,sha256=digest,saved_at_s=calendar_time_s})
            ok,row=store.read(id)
            if not ok or row==nil then return nil,'stage_failed' end
        end
        if not verify(row,'protected',id,hash,bytes,digest) then
            if not verify(row,'offloading',id,hash,bytes,digest) then return nil,'invalid_staged_batch' end
            store.commit(id,digest,calendar_time_s)
            ok,row=store.read(id)
            if not ok or not verify(row,'protected',id,hash,bytes,digest) then return nil,'commit_unverified' end
        end
        return {id=id,contract=contract,sha256=digest,protected_at_s=row.saved_at_s,
            return_count=n,released_storage_units=storage}
    end)
end

-- Read back a single committed artifact. The Office still separately requires
-- the campaign machine's protected ID and the committed manifest entry.
function Transfer.read_protected(store, hash, id)
    if not valid_id(id) then return nil end
    local ok,row=store.read(id)
    if not ok or not verify(row,'protected',id,hash) then return nil end
    local parsed,artifact=pcall(J.decode,row.bytes)
    if not parsed or type(artifact)~='table' or artifact.id~=id
        or artifact.contract~=contract or artifact.schema_version~=1
        or type(artifact.lidar_slices)~='table' or #artifact.lidar_slices==0 then return nil end
    return {id=id,contract=contract,stage='protected',lidar_slices=artifact.lidar_slices}
end
