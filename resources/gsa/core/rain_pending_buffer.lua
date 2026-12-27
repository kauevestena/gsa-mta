-- Server-owned detached HIST-08 vehicle buffer. No client packet intake,
-- actual account debit, upload or campaign settlement lives here.
local Capture=assert(GSA.rain_capture)
local Buffer={}
GSA.rain_pending_buffer=Buffer
local function integer(n,lo,hi)
    return type(n)=='number' and n==n and n>=lo and n<=hi and n%1==0
end
local function clone(v)
    if type(v)~='table' then return v end
    local out={}
    for k,x in pairs(v) do out[k]=clone(x) end
    return out
end
local function units(n)return math.floor((n+999)/1000)end

function Buffer.new()
    local pending,count,latest,skipped={},0,0,0
    local active,unresolved,busy
    return {
        -- Resource rows are trusted snapshots from the future owner.
        -- This buffer owns the pending counts, not the caller.
        capture=function(_,tick,field,heading,rack_error,resources,sampler)
            if active or busy then return nil,'offloading_or_sampling' end
            if unresolved then return nil,'resolve_prior_offload' end
            if not integer(tick,1,2^43-1) then return nil,'invalid_slice' end
            if tick<=latest then return nil,'out_of_order' end
            if type(resources)~='table' then return nil,'invalid_capacity' end
            busy=true
            local ok,result,why=pcall(Capture.prepare,tick,field,heading,rack_error,{
                pending_returns=count,pending_slices=#pending,protected_returns=resources.protected_returns,
                free_units=resources.free_units,remaining_autonomy_s=resources.remaining_autonomy_s,
                gimbalina_fled=resources.gimbalina_fled},sampler)
            busy=false
            if not ok then return nil,'invalid_slice' end
            if not result then
                if why=='capacity' then skipped=skipped+1 end
                return nil,why
            end
            pending[#pending+1],count,latest=clone(result.pending),result.pending_returns,tick
            return result.units_taken
        end,
        counts=function()return count,#pending,units(count),skipped end,
        snapshot=function()return clone(pending)end,
        lease_pending=function(_,id)
            if type(id)~='string' or #id<1 or #id>96 or not id:match('^[%w_-]+$') then
                return nil,'invalid_transfer'
            end
            if active or busy then return nil,'offloading_or_sampling' end
            if unresolved and id~=unresolved then return nil,'resolve_prior_offload' end
            if count==0 then return nil,'empty' end
            local token,n,slices,size={},count,#pending,units(count)
            active=token
            local function current()return active==token end
            return {
                id=id,return_count=n,slice_count=slices,storage_units=size,current=current,
                read_slice=function(index)
                    if not current() or not integer(index,1,slices) then return nil end
                    return clone(pending[index])
                end,
                pause=function()
                    if not current() then return false end
                    active,unresolved=nil,id
                    return true
                end,
                cancel_unwritten=function()
                    if not current() or unresolved then return false end
                    active=nil
                    return true
                end,
                -- Future server coordinator must first verify BOTH the
                -- durable exact copy and the matching protected-batch mark.
                -- This method is not a custody API and is never exposed to clients.
                release_verified=function()
                    if not current() then return nil,'stale_lease' end
                    active,unresolved,pending,count=nil,nil,{},0
                    return size
                end,
            }
        end,
    }
end
