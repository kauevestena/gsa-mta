-- Bridge one bounded vehicle lease to the nonblocking native store.
-- This is server-only infrastructure. No player sign-in, keybind or campaign
-- save adapter is registered here.
local T={}
GSA.tunnel_async_transfer=T
local Chunks=GSA.tunnel_chunks
local steps=128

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
    advance=function()
        if completed then return end
        if not valid() then return fail('interrupted') end
        local kind,item=prep.step(steps)
        if kind=='progress' then
            schedule(advance)
        elseif kind=='chunk' then
            store.stage(id,item,function(staged)
                if not valid() then return fail('interrupted') end
                if not staged then return fail('stage_unverified') end
                schedule(advance)
            end)
        elseif kind=='complete' then
            store.commit(item,calendar_s,valid,function(committed,receipt)
                if not lease.current() then return fail('interrupted') end
                if not committed or not receipt or receipt.sha256~=item.sha256
                    or not receipt.manifest or receipt.manifest.id~=id then return fail('commit_unverified') end
                -- If the car moved after the final commit was dispatched,
                -- reconcile the durable batch; never publish a candidate
                -- after movement. A lost/replaced vehicle is handled above.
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
        else
            fail('prepare_failed')
        end
    end
    schedule(advance)
end
