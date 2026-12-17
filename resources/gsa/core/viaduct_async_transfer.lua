-- Joins frozen raw vehicle bytes to an assignment-bound HIST-07 store.
-- Server caller supplies pad/contract eligibility and the independent
-- campaign step. No player command, survey approval or payment is added.
local T={}
GSA.viaduct_async_transfer=T
local C=assert(GSA.viaduct_chunks)
local rows_per_tick, max_writes=128,4

local function clock(t)
    return type(t)=='number' and t>=0 and t<math.huge
end

-- schedule(fn) queues a later engine tick. mark_protected must persist and
-- read back the exact matching protected marker in the active assignment;
-- it must not manufacture a positive result from the storage receipt alone.
function T.start(buffer,store,hash,assignment,id,calendar_s,schedule,eligible,mark_protected,done)
    if not clock(calendar_s) then return done(false,'invalid_transfer_clock') end
    if eligible(assignment)~=true then return done(false,'unload_ineligible') end
    local lease,why=buffer:lease_pending(id)
    if not lease then return done(false,why) end
    local finished,started_write,queued,prepared,in_flight=false,false,false,nil,0
    local function fail(reason)
        if finished then return end
        finished=true
        if started_write or not lease.cancel_unwritten() then lease.pause() end
        done(false,reason)
    end
    local prep,invalid=C.prepare(lease,assignment,hash)
    if not prep then return fail(invalid) end
    local function valid()
        return not finished and lease.current() and eligible(assignment)==true
    end

    local advance
    local function wake()
        if finished or queued then return end
        queued=true
        schedule(function()
            queued=false
            advance()
        end)
    end

    local function publish(item)
        local acknowledged=false
        store.commit(item,calendar_s,valid,function(ok,durable)
            if finished or acknowledged then return end
            acknowledged=true
            if not lease.current() then return fail('interrupted') end
            if not ok or not C.check_manifest(durable,assignment,hash)
                    or durable.manifest.id~=id or durable.sha256~=item.sha256
                    or not clock(durable.saved_at) then return fail('commit_unverified') end
            local verified=durable.saved_at
            local digest=durable.sha256
            -- If the pad was left after SQLite committed, reconcile the
            -- existing receipt; the campaign must still verify assignment.
            mark_protected(assignment,id,digest,function(marker)
                if finished then return end
                if not lease.current() then return fail('interrupted') end
                if type(marker)~='table' or marker.assignment_id~=assignment or marker.id~=id
                        or marker.sha256~=digest or marker.stage~='protected' then return fail('campaign_unverified') end
                local released=lease.release_verified()
                if released==nil then return fail('interrupted') end
                finished=true
                done(true,{assignment_id=assignment,id=id,sha256=digest,protected_at_s=verified,
                    return_count=lease.return_count,released_storage_units=released})
            end)
        end)
    end

    advance=function()
        if finished then return end
        if not valid() then return fail('interrupted') end
        if prepared then
            if in_flight==0 then
                local item=prepared
                prepared=nil
                publish(item)
            end
            return
        end
        if in_flight>=max_writes then return end
        local kind,item=prep.step(rows_per_tick)
        if kind=='progress' then
            wake()
        elseif kind=='chunk' then
            in_flight=in_flight+1
            started_write=true
            local acknowledged=false
            store.stage(id,item,function(staged)
                if finished or acknowledged then return end
                acknowledged=true
                in_flight=in_flight-1
                if not valid() then return fail('interrupted') end
                if not staged then return fail('stage_unverified') end
                wake()
            end)
            if in_flight<max_writes then wake() end
        elseif kind=='complete' then
            prepared=item
            if in_flight==0 then wake() end
        else
            fail('prepare_failed')
        end
    end
    wake()
end
