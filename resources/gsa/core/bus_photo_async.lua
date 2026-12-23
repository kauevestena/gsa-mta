-- Async reference bridge between the ordinary HIST-05 metadata/preflight
-- and the native SQLite store. Caller must supply one server-owned, leased
-- field snapshot. This module never installs a client event or mutates it.
local M={}
GSA.bus_photo_async=M
local B,J,O=GSA.bus_photo_batch,GSA.codec,GSA.bus_photo_offload

local function finite_clock(t)
    return type(t)=='number' and t==t and t>=0 and t<math.huge
end
local function digest(hash,bytes)
    local ok,value=pcall(hash,bytes)
    if ok and type(value)=='string' and #value==64 and not value:find('[^0-9a-f]') then return value end
end

function M.protect(state,source,store,hash,lease_valid,done)
    if type(done)~='function' then return false end
    local settled=false
    local function finish(receipt,reason)
        if settled then return end
        settled=true
        done(receipt,reason)
    end
    if type(store)~='table' or type(store.read)~='function' or type(store.stage)~='function'
        or type(store.commit)~='function' or type(store.read_manifest)~='function'
        or type(store.read_protected)~='function' or type(hash)~='function'
        or type(lease_valid)~='function' then return finish(nil,'invalid_store_or_lease') end
    local prepared,why=B.prepare(state,source)
    if not prepared then return finish(nil,why) end
    local safe,snapshot=pcall(J.encode,state)
    if not safe then return finish(nil,'invalid_offload_state') end
    local function still_valid()
        if settled then return false end
        local valid,held=pcall(lease_valid)
        if not valid or held~=true then return false end
        local serializable,current=pcall(J.encode,state)
        return serializable and current==snapshot
    end
    if not still_valid() then return finish(nil,'lease_lost') end
    local sha=digest(hash,prepared.bytes)
    if not sha then return finish(nil,'hash_failed') end
    local function exact(row,stage)
        return type(row)=='table' and row.id==prepared.id and row.contract==prepared.contract
            and row.stage==stage and row.bytes==prepared.bytes and row.sha256==sha
            and finite_clock(row.saved_at_s) and digest(hash,row.bytes)==sha
    end

    -- Backend callbacks are one-shot, even in a broken store double. At
    -- each continuation the original snapshot must still be leased.
    local function once(f)
        local called=false
        return function(...)
            if settled or called then return end
            called=true
            if not still_valid() then return finish(nil,'lease_lost') end
            return f(...)
        end
    end
    local function verify_protected(status,row)
        if not exact(row,'protected') then return finish(nil,'commit_unverified') end
        local stamp=row.saved_at_s
        store.read_manifest(prepared.id,once(function(ok,manifest)
            if not ok or type(manifest)~='table' or manifest.id~=prepared.id
                or manifest.contract~=prepared.contract or manifest.sha256~=sha
                or manifest.committed_at_s~=stamp then return finish(nil,'manifest_unverified') end
            store.read_protected(prepared.id,once(function(read,protected)
                if not read or type(protected)~='table' or protected.id~=prepared.id
                    or protected.contract~=prepared.contract or protected.sha256~=sha
                    or protected.bytes~=prepared.bytes or protected.protected_at_s~=stamp
                    or digest(hash,protected.bytes)~=sha then return finish(nil,'protected_readback_failed') end
                local result=O.transition(state,status)
                if not result or not result.pending_transfer_completed then return finish(nil,'transition_not_ready') end
                finish({id=prepared.id,contract=prepared.contract,sha256=sha,
                    protected_at_s=stamp,custody_status=status,transition=result})
            end))
        end))
    end
    local function inspect(row)
        if exact(row,'protected') then return verify_protected('IdempotentNoOp',row) end
        if not exact(row,'offloading') then return finish(nil,'invalid_staged_batch') end
        store.commit(prepared.id,prepared.bytes,sha,prepared.calendar_time_s,still_valid,once(function()
            -- The command ACK, even a lost/failed ACK, is not custody.
            -- Re-read the protected row and its manifest before releasing.
            store.read(prepared.id,once(function(ok,committed)
                if not ok then return finish(nil,'commit_unverified') end
                verify_protected('Executed',committed)
            end))
        end))
    end
    store.read(prepared.id,once(function(ok,row)
        if not ok then return finish(nil,'read_failed') end
        if row~=nil then return inspect(row) end
        store.stage({id=prepared.id,contract=prepared.contract,stage='offloading',bytes=prepared.bytes,
            sha256=sha,saved_at_s=prepared.calendar_time_s},once(function()
            -- Independent readback instead of an optimistic write status.
            store.read(prepared.id,once(function(read,staged)
                if not read or not staged then return finish(nil,'stage_failed') end
                inspect(staged)
            end))
        end))
    end))
    return true
end
return M
