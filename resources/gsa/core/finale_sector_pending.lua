-- Original HIST-11 onboard accounting. No transfer, payout or playable route.
GSA = GSA or {}
local B = {}
GSA.finale_sector_pending = B
local Slice = GSA.finale_sector_slice
local max_pending, max_contract = 48000, 160000

local function whole(n,max)
    return type(n)=='number' and n>=0 and n<=max and n%1==0
end

local function units(n)
    return math.floor((n+999)/1000)
end

function B.new()
    local packet_list, returns, frames, newest, sector = {},0,0,0,nil
    return {
        -- capacity is authoritative vehicle/contract state at capture.
        -- The caller consumes the returned incremental storage that tick.
        append=function(_,slice,capacity)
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
    }
end
