-- Original HIST-11 onboard accounting. No transfer, payout or playable route.
GSA = GSA or {}
local B = {}
GSA.finale_sector_pending = B
local Slice, Field = GSA.finale_sector_slice, GSA.finale_sector_field
local max_pending, max_contract = 48000, 160000

local function whole(n,max)
    return type(n)=='number' and n>=0 and n<=max and n%1==0
end

local function units(n)
    return math.floor((n+999)/1000)
end

function B.new()
    local packet_list, returns, frames, newest, sector = {},0,0,0,nil
    local active, unresolved_id, unresolved_digest, last_released_id
    return {
        -- capacity is authoritative vehicle/contract state at capture.
        -- The caller consumes the returned incremental storage that tick.
        append=function(_,slice,capacity)
            if active then return nil,'offloading' end
            if unresolved_id then return nil,'resolve_prior_offload' end
            if type(capacity)~='table' or not whole(capacity.protected_returns,max_contract)
                    or not whole(capacity.free_storage,2^53-1)
                    or type(capacity.autonomy_s)~='number' or capacity.autonomy_s~=capacity.autonomy_s
                    or not (capacity.autonomy_s<math.huge and capacity.autonomy_s>=0)
                    or type(capacity.crew_fled)~='boolean' then
                return nil,'invalid_capacity'
            end
            if #packet_list>=max_pending or capacity.autonomy_s<=0 or capacity.crew_fled then
                return nil,'capacity'
            end
            local ok,raw=pcall(Slice.copy_raw,slice)
            if not ok then return nil,'invalid_slice' end
            if raw.tick<=newest then return nil,'out_of_order' end
            local corridor=raw.finale_ranges.corridor
            if sector and sector~=corridor then return nil,'different_sector' end
            local count=returns+#raw.returns
            local delta=units(count)-units(returns)
            if count>max_pending or count+capacity.protected_returns>max_contract or delta>capacity.free_storage then
                return nil,'capacity'
            end
            packet_list[#packet_list+1], returns, newest, sector = raw,count,raw.tick,corridor
            if raw.pavement_frame then frames=frames+1 end
            return delta
        end,
        status=function()
            -- Same as the original city offload prerequisite for a
            -- pure finale batch. A camera-only slice binds the sector
            -- but does not, on its own, make a batch requestable.
            return {sector=sector,return_count=returns,frame_count=frames,slice_count=#packet_list,
                storage_units=units(returns),has_offload_evidence=returns>0}
        end,
        read_slice=function(_,index)
            if whole(index,#packet_list) and index>0 then return Slice.copy_raw(packet_list[index]) end
        end,
        -- Only the future server coordinator sees this bounded read
        -- handle. It does not perform I/O or claim storage/progression.
        lease_pending=function(_,id,state,position)
            if type(id)~='string' or #id==0 or #id>96 or not id:match('^[%w_-]+$') then
                return nil,'invalid_transfer'
            end
            if active then return nil,'offloading' end
            if unresolved_id and unresolved_id~=id then return nil,'resolve_prior_offload' end
            if id==last_released_id then return nil,'already_released' end
            if returns==0 then return nil,'empty' end
            if type(state)~='table' then return nil,'unload_ineligible' end
            -- The selected sector and evidence counts are owned by
            -- this buffer, never supplied by a caller's claimed pad.
            local gate={contract=state.contract,area=state.area,product=state.product,mode=state.mode,
                state=state.state,speed_m_s=state.speed_m_s,now_s=state.now_s,expires_s=state.expires_s,
                first_slice_corridor=sector,pending_lidar_returns=returns}
            if Field.offload_sector(gate,position)~=sector then return nil,'unload_ineligible' end
            local token, n, count, bound_sector, charge = {},returns,#packet_list,sector,units(returns)
            active=token
            local sealed=unresolved_digest
            local function current() return active==token end
            local function matches(receipt)
                return type(receipt)=='table' and receipt.id==id and receipt.sector==bound_sector
                    and receipt.return_count==n and receipt.slice_count==count and receipt.storage_units==charge
                    and receipt.sha256==sealed
            end
            return {
                id=id, sector=bound_sector, return_count=n, slice_count=count, storage_units=charge,
                current=current,
                read_slice=function(index)
                    if current() and whole(index,count) and index>0 then return Slice.copy_raw(packet_list[index]) end
                end,
                -- The coordinator computes this from the immutable lease
                -- bytes before dispatching any write. A retry must use
                -- the same digest and ID, not any other durable record.
                seal=function(sha256)
                    if not current() or type(sha256)~='string' or #sha256~=64
                            or not sha256:match('^[0-9a-f]+$') or (sealed and sealed~=sha256) then return false end
                    sealed=sha256
                    return true
                end,
                cancel_unwritten=function()
                    if not current() or unresolved_id or sealed then return false end
                    active=nil
                    return true
                end,
                pause=function()
                    if not current() then return false end
                    active,unresolved_id,unresolved_digest=nil,id,sealed
                    return true
                end,
                -- Both receipts are supplied by trusted server adapters.
                -- No caller-provided success flag or old handle clears data.
                release_verified=function(durable,campaign)
                    if not current() then return nil,'stale_lease' end
                    if not sealed then return nil,'unsealed_lease' end
                    if not matches(durable) or durable.durable~=true or not matches(campaign)
                            or campaign.protected~=true or durable.sha256~=campaign.sha256 then
                        active,unresolved_id,unresolved_digest=nil,id,sealed
                        return nil,'commit_unverified'
                    end
                    active,unresolved_id,unresolved_digest,last_released_id,packet_list,returns,frames,sector=nil,nil,nil,id,{},0,0,nil
                    return charge
                end,
            }
        end,
    }
end
