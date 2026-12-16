-- Vehicle-side HIST-06 raw buffer. Only an authoritative server capture
-- adapter may supply a slice or the current vehicle/contract capacity.
-- A pending snapshot is not an Office artifact or a transfer receipt.
local B = {max_pending_returns=48000, max_contract_returns=160000}
GSA.tunnel_buffer = B
local S = GSA.tunnel_slice
local max_tick, slots = 2^43-1, 1024
local profiles = {['lidar-bench']=true, ['lidar-l5']=true, ['lidar-l6']=true}

local function finite(x)
    return type(x)=='number' and x==x and math.abs(x)<math.huge
end

local function integer(x, lo, hi)
    return finite(x) and x>=lo and x<=hi and x%1==0
end

local function units(n)
    return math.floor((n+999)/1000)
end

local function antenna(row)
    if type(row)~='table' then return nil end
    for _, key in ipairs({'origin','east','north','up'}) do
        if not finite(row[key]) or row[key]<=0 or row[key]>=25 then return nil end
    end
    return {origin=row.origin,east=row.east,north=row.north,up=row.up}
end

local function copy_slice(s)
    local ranges=s.tunnel_ranges
    if type(ranges)~='table' or ranges.corridor~=nil or not integer(ranges.station,0,24)
        or (ranges.zupt_portal~=nil and ranges.zupt_portal~=0 and ranges.zupt_portal~=1)
        or not profiles[s.profile_id] or type(s.rack_calibrated)~='boolean'
        or s.time_s~=s.tick/60 or not S.valid_mount(s.mount) then return nil end
    local front,rear=antenna(ranges.front),antenna(ranges.rear)
    if not front or not rear then return nil end
    local returns={}
    for i,r in ipairs(s.returns) do
        if not S.valid_measurement(r) or not finite(r.azimuth_rad) or not finite(r.elevation_rad) then return nil end
        returns[i]={azimuth_rad=r.azimuth_rad,elevation_rad=r.elevation_rad,range_m=r.range_m,
            intensity=r.intensity,number=r.number,total=r.total,rain=r.rain}
    end
    local l,q=s.mount.lever_arm_body_m,s.mount.sensor_to_body_xyzw
    return {tick=s.tick,time_s=s.time_s,profile_id=s.profile_id,rack_calibrated=s.rack_calibrated,
        mount={time_offset_s=s.mount.time_offset_s,lever_arm_body_m={l[1],l[2],l[3]},
            sensor_to_body_xyzw={q[1],q[2],q[3],q[4]}},
        tunnel_ranges={station=ranges.station,front=front,rear=rear,zupt_portal=ranges.zupt_portal},returns=returns}
end

function B.new()
    local pending, returns, newest = {}, 0, 0
    local busy, unresolved_id, active_lease=false,nil,nil
    local function snapshot()
        local out={}
        for i,s in ipairs(pending) do out[i]=copy_slice(s) end
        return out
    end
    return {
        append=function(_, slice, protected_returns, free_vehicle_units)
            if busy or active_lease then return nil,'offloading' end
            if unresolved_id then return nil,'resolve_prior_offload' end
            if not integer(protected_returns,0,B.max_contract_returns)
                or not integer(free_vehicle_units,0,2^53-1) then return nil,'invalid_capacity' end
            if type(slice)~='table' or not integer(slice.tick,1,max_tick)
                or not S.valid_return_array(slice.returns,1,slots) then return nil,'invalid_slice' end
            if slice.tick<=newest then return nil,'out_of_order' end
            local next_count=returns+#slice.returns
            local storage=units(next_count)-units(returns)
            if next_count>B.max_pending_returns or next_count+protected_returns>B.max_contract_returns
                or storage>free_vehicle_units then return nil,'capacity' end
            local raw=copy_slice(slice)
            if not raw then return nil,'invalid_slice' end
            pending[#pending+1],returns,newest=raw,next_count,raw.tick
            return storage
        end,
        counts=function() return returns,units(returns),#pending end,
        pending_snapshot=snapshot,
        -- Internal synchronous lease. No acquisition or vehicle-loss mutation
        -- can interleave with a server-side writer using this buffer.
        protect_pending=function(_, id, write)
            if busy or active_lease then return nil,'offloading' end
            if unresolved_id and id~=unresolved_id then return nil,'resolve_prior_offload' end
            if returns==0 then return nil,'empty' end
            busy=true
            local ok, receipt, reason=pcall(write,snapshot(),returns,units(returns))
            busy=false
            -- An unverified commit may have reached durable storage. Freeze
            -- precisely these bytes for the same-ID retry; never re-envelope
            -- them with a new batch ID or with newly acquired samples.
            if not ok then
                unresolved_id=id
                return nil,'write_failed'
            end
            if not receipt then
                if reason=='commit_unverified' then unresolved_id=id end
                return nil,reason
            end
            pending,returns,unresolved_id={},0,nil
            return receipt
        end,
        -- A bounded reader for asynchronous transport. The holder gets
        -- detached copies one slice at a time; a stale callback cannot clear
        -- samples written after recovery or after a different lease starts.
        lease_pending=function(_, id)
            if type(id)~='string' or #id==0 or #id>96 or not id:match('^[%w_-]+$') then
                return nil,'invalid_transfer'
            end
            if busy or active_lease then return nil,'offloading' end
            if unresolved_id and id~=unresolved_id then return nil,'resolve_prior_offload' end
            if returns==0 then return nil,'empty' end
            local token={}
            active_lease=token
            local n,size=returns,units(returns)
            local function current() return active_lease==token end
            return {
                id=id, return_count=n, storage_units=size, slice_count=#pending,
                current=current,
                read_slice=function(i)
                    if not current() or not integer(i,1,#pending) then return nil end
                    return copy_slice(pending[i])
                end,
                pause=function()
                    if not current() then return false end
                    active_lease,unresolved_id=nil,id
                    return true
                end,
                -- The transfer coordinator calls this solely after both
                -- the durable marker and the separate campaign mark agree.
                release_verified=function()
                    if not current() then return nil,'stale_lease' end
                    active_lease,unresolved_id,pending,returns=nil,nil,{},0
                    return size
                end,
            }
        end,
        -- Vehicle recovery destroys only pending data. Retain the physical
        -- tick high-water mark so recovery cannot recycle a sample ID.
        lose_pending=function()
            if busy then return nil,'offloading' end
            local n,storage=returns,units(returns)
            pending,returns,unresolved_id,active_lease={},0,nil,nil
            return n,storage
        end
    }
end
