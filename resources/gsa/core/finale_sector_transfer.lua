-- Drives the prepared HIST-11 buffer to durable server storage while
-- leaving the independent campaign receipt and vehicle release to its owner.
local T={}
GSA.finale_sector_transfer=T
local Chunks=assert(GSA.finale_sector_chunks)
local rows_per_tick=128

local function clock(t)
    return type(t)=='number' and t>=0 and t<math.huge
end

-- The caller first gets the ordinary matching-pad lease. current_site()
-- rechecks current player, vehicle and assignment without advancing them.
-- pump(fn) must schedule a later tick, not run fn recursively.
function T.store(lease,career,assignment,when,hash,stage,publish,pump,current_site,done)
    if not clock(when) or type(current_site)~='function' or type(stage)~='function'
            or type(publish)~='function' or type(pump)~='function' then return done(nil,'invalid_transfer') end
    if type(lease)~='table' or type(lease.current)~='function'
            or type(lease.pause)~='function' or type(lease.cancel_unwritten)~='function' then
        return done(nil,'invalid_lease')
    end
    local finished,queued,busy,sealed=false,false,false,false
    local function fail(reason)
        if finished then return end
        finished=true
        if lease.current() and (sealed or not lease.cancel_unwritten()) then lease.pause() end
        done(nil,reason)
    end
    local function valid()
        return not finished and lease.current() and current_site()==true
    end
    if not valid() then return fail('interrupted') end
    local id,sector=lease.id,lease.sector
    local n,count,units=lease.return_count,lease.slice_count,lease.storage_units
    local worker,why=Chunks.prepare(lease,assignment,hash)
    if not worker then return fail(why) end
    local advance,receipt,expected,writing_session
    local function wake()
        if finished or queued or busy then return end
        queued=true
        pump(function()
            queued=false
            advance()
        end)
    end
    local function report(durable)
        if not valid() then return fail('interrupted') end
        if type(durable)~='table' or durable.durable~=true
                or durable.id~=id or durable.assignment_id~=assignment or durable.sector~=sector
                or durable.sha256~=expected.sha256 or durable.return_count~=n or durable.slice_count~=count
                or durable.storage_units~=units or not clock(durable.stored_at) then
            return fail('storage_unverified')
        end
        -- Deliberately leave this matching lease live and sealed. Only a
        -- separate trusted campaign confirmation can release its packets.
        finished=true
        done(durable)
    end
    advance=function()
        if finished or busy then return end
        if not valid() then return fail('interrupted') end
        local event,body=worker.step(rows_per_tick)
        if event=='progress' then return wake() end
        if event=='chunk' then
            if not writing_session then return wake() end -- No writes before seal.
            local called=false
            busy=true
            return writing_session.push(body.ordinal,body.bytes,function(ok)
                if finished or called then return end
                called,busy=true,false
                if not valid() then return fail('interrupted') end
                if ok~=true then return fail('stage_unverified') end
                wake()
            end)
        end
        if event~='complete' then return fail('prepare_failed') end
        if not writing_session then
            sealed=true
            receipt=body
            expected={id=id,assignment_id=assignment,sector=sector,sha256=receipt.sha256,
                return_count=n,slice_count=count,storage_units=units}
            local called=false
            busy=true
            return stage(career,receipt,expected,function(ok,session)
                if finished or called then return end
                called,busy=true,false
                if not valid() then return fail('interrupted') end
                if ok~=true or type(session)~='table' then return fail('stage_unverified') end
                writing_session=session
                worker=Chunks.prepare(lease,assignment,hash)
                if not worker then return fail('prepare_failed') end
                wake()
            end)
        end
        if body.sha256~=expected.sha256 then return fail('seal_mismatch') end
        local ready=writing_session.finish()
        if type(ready)~='table' or ready.id~=id or ready.sector~=sector or ready.assignment_id~=assignment
                or ready.sha256~=expected.sha256 or ready.staged_chunks~=#receipt.manifest.chunks then
            return fail('stage_unverified')
        end
        busy=true
        publish(career,receipt,expected,when,valid,function(durable)
            if not finished then report(durable) end
        end)
    end
    wake()
end
