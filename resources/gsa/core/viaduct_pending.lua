-- Vehicle-side HIST-07 raw buffer. A snapshot here is pending evidence,
-- not a storage receipt or an Office input. A lease is only a bounded
-- handoff to the future server-side custody coordinator.
GSA = GSA or {}
local B = {}
GSA.viaduct_pending = B
local Polar = assert(GSA.tunnel_slice)
local Range = assert(GSA.viaduct_field_range)
local CAP, TOTAL, SLOTS = 48000, 160000, 1024
local profiles = {['lidar-bench']=true, ['lidar-l5']=true, ['lidar-l6']=true}

local function finite(v)
    return type(v)=='number' and v==v and math.abs(v)<math.huge
end

local function integer(v, low, high)
    return finite(v) and v>=low and v<=high and v%1==0
end

local function units(n)
    return math.floor((n+999)/1000)
end

-- Pure capacity transition shared by the authoritative append and the
-- boundary replay. Only the caller knows real vehicle/contract capacity.
function B.admit(pending, slices, protected, incoming, free_units, autonomy, fled)
    if not integer(pending,0,CAP) or not integer(slices,0,pending)
        or not integer(protected,0,TOTAL) or not integer(incoming,0,SLOTS)
        or not integer(free_units,0,2^53-1) or not finite(autonomy)
        or type(fled)~='boolean' then return nil,'invalid_capacity' end
    if incoming==0 then return nil,'empty' end
    local next_count = pending+incoming
    local charge = units(next_count)-units(pending)
    if slices>=CAP or next_count>CAP or next_count+protected>TOTAL
        or autonomy<=0 or fled or charge>free_units then return nil,'capacity' end
    return charge
end

local function antenna(row)
    return {origin=row.origin,east=row.east,north=row.north,up=row.up}
end

local function copy(s)
    local bearings, lever, rotation = s.viaduct_ranges, s.mount.lever_arm_body_m, s.mount.sensor_to_body_xyzw
    local returns = {}
    for i, r in ipairs(s.returns) do
        returns[i] = {azimuth_rad=r.azimuth_rad,elevation_rad=r.elevation_rad,range_m=r.range_m,
            intensity=r.intensity,number=r.number,total=r.total,rain=r.rain}
    end
    return {tick=s.tick,time_s=s.time_s,profile_id=s.profile_id,rack_calibrated=s.rack_calibrated,
        viaduct_ranges={corridor='port_viaduct',station=bearings.station,
            front=antenna(bearings.front),rear=antenna(bearings.rear)},
        mount={lever_arm_body_m={lever[1],lever[2],lever[3]},time_offset_s=0,
            sensor_to_body_xyzw={rotation[1],rotation[2],rotation[3],rotation[4]}},returns=returns}
end

function B.new()
    local pending, count, latest, skipped = {}, 0, 0, 0
    local active, unresolved_id
    return {
        append=function(_, s, protected_count, free_units, autonomy, fled)
            if active then return nil,'offloading' end
            if unresolved_id then return nil,'resolve_prior_offload' end
            if type(s)~='table' or not Polar.valid_return_array(s.returns,0,SLOTS) then return nil,'invalid_slice' end
            if #s.returns==0 then return nil,'empty' end
            if not integer(s.tick,1,2^43-1) or s.time_s~=s.tick/60
                or not profiles[s.profile_id] or type(s.rack_calibrated)~='boolean'
                or not Polar.valid_mount(s.mount)
                or not pcall(Range.solve,s.viaduct_ranges,s.time_s) then return nil,'invalid_slice' end
            if s.tick<=latest then return nil,'out_of_order' end
            for _, r in ipairs(s.returns) do
                if not Polar.valid_measurement(r) or not finite(r.azimuth_rad) or not finite(r.elevation_rad) then
                    return nil,'invalid_slice'
                end
            end
            local charge, reason = B.admit(count,#pending,protected_count,#s.returns,free_units,autonomy,fled)
            if charge==nil then
                if reason=='capacity' then skipped=skipped+1 end
                return nil,reason
            end
            pending[#pending+1], count, latest = copy(s), count+#s.returns, s.tick
            return charge
        end,
        counts=function() return count,#pending,units(count),skipped end,
        pending_snapshot=function()
            local snapshot={}
            for i,s in ipairs(pending) do snapshot[i]=copy(s) end
            return snapshot
        end,
        -- The coordinator must check pad/contract eligibility separately.
        -- Its ID must identify this exact batch in durable storage. An
        -- unverified write freezes these same bytes for a same-ID retry.
        lease_pending=function(_, id)
            if type(id)~='string' or #id<1 or #id>96 or not id:match('^[%w_-]+$') then
                return nil,'invalid_transfer'
            end
            if active then return nil,'offloading' end
            if unresolved_id and id~=unresolved_id then return nil,'resolve_prior_offload' end
            if count==0 then return nil,'empty' end
            local token, n, slices, size = {}, count, #pending, units(count)
            active=token
            local function current() return active==token end
            return {
                id=id, return_count=n, slice_count=slices, storage_units=size, current=current,
                read_slice=function(i)
                    if not current() or not integer(i,1,slices) then return nil end
                    return copy(pending[i])
                end,
                pause=function()
                    if not current() then return false end
                    active,unresolved_id=nil,id
                    return true
                end,
                -- Only for a first attempt known not to have started a
                -- write. A paused attempt may already exist on disk.
                cancel_unwritten=function()
                    if not current() or unresolved_id then return false end
                    active=nil
                    return true
                end,
                -- Only the server coordinator calls this, after confirming
                -- both the durable copy and the active contract's matching
                -- protected-batch mark. No custody is performed here.
                release_verified=function()
                    if not current() then return nil,'stale_lease' end
                    active,unresolved_id,pending,count=nil,nil,{},0
                    return size
                end,
            }
        end,
    }
end
