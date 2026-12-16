-- Bridge one bounded vehicle lease to the nonblocking native store.
-- This is server-only infrastructure. No player sign-in, keybind or campaign
-- save adapter is registered here.
local T={}
GSA.tunnel_async_transfer=T
local Chunks=GSA.tunnel_chunks
local steps=128
local max_pending_writes=4

-- schedule(fn) queues work for a later engine tick, not an inline call.
-- eligibility and protect_campaign remain authoritative server callbacks;
-- the latter confirms that the exact durable batch/manifest identity was
-- stored (or was already stored) independently of vehicle contents.
function T.start(buffer,store,hash,id,calendar_s,schedule,eligible,protect_campaign,done)
    if eligible()~=true then return done(false,'unload_ineligible') end
    if type(calendar_s)~='number' or calendar_s~=calendar_s or calendar_s<0 or calendar_s>=math.huge then
        return done(false,'invalid_transfer_clock')
    end
    local lease,why=buffer:lease_pending(id)
    if not lease then return done(false,why) end
    local completed=false
    local function fail(reason)
        if completed then return end
        completed=true
        lease.pause()
        done(false,reason)
    end
    local function valid() return not completed and lease.current() and eligible()==true end
    local prep=Chunks.prepare(id,lease.return_count,lease.slice_count,lease.read_slice,hash)
    local advance
    local pending, queued, prepared = 0, false, nil
    local function wake()
        if completed or queued then return end
        queued=true
        schedule(function()
            queued=false
            advance()
        end)
    end
    local function commit(item)
        store.commit(item,calendar_s,valid,function(committed,receipt)
            if not lease.current() then return fail('interrupted') end
            if not committed or not receipt or receipt.sha256~=item.sha256
                or not receipt.manifest or receipt.manifest.id~=id then return fail('commit_unverified') end
            -- If the car moved after the final commit was dispatched,
            -- reconcile the durable batch without touching a replaced one.
            protect_campaign(id,receipt.sha256,function(protected)
                if not lease.current() then return fail('interrupted') end
                if protected~=true then return fail('campaign_unverified') end
                local released=lease.release_verified()
                if released==nil then return fail('interrupted') end
                completed=true
                done(true,{id=id,sha256=receipt.sha256,return_count=lease.return_count,
                    released_storage_units=released})
            end)
        end)
    end
    advance=function()
        if completed then return end
        if not valid() then return fail('interrupted') end
        if prepared then
            if pending==0 then
                local item=prepared
                prepared=nil
                commit(item) -- All stage acknowledgements preceded this CAS.
            end
            return
        end
        if pending>=max_pending_writes then return end
        local kind,item=prep.step(steps)
        if kind=='progress' then
            wake()
        elseif kind=='chunk' then
            pending=pending+1
            store.stage(id,item,function(staged)
                pending=pending-1
                if not valid() then return fail('interrupted') end
                if not staged then return fail('stage_unverified') end
                wake()
            end)
            -- Up to four immutable writes can overlap preparation.
            if pending<max_pending_writes then wake() end
        elseif kind=='complete' then
            prepared=item
            if pending==0 then wake() end
        else
            fail('prepare_failed')
        end
    end
    wake()
end
