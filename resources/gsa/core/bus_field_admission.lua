-- Trusted host seam: recorded modeled navigation and scheduler observations
-- to an owned pending buffer. No native camera, account, store or settlement.
local M={}
GSA.bus_field_admission=M
local faces={'front','right','back','left','up','down'}
local max_sequence=9007199254740991
local function whole(n)return type(n)=='number' and n>=0 and n<=max_sequence and n%1==0 end
function M.new()
    local buffer=GSA.bus_photo_buffer.new()
    local next_sequence={}
    for _,face in ipairs(faces) do next_sequence[face]=0 end
    local last_tick,last_time=-1,-1
    return {
        buffer=buffer,
        admit=function(_,navigation,platform,physical,calendar_s,tick,resources,queues,occluded,environment)
            if not whole(tick) or tick<=last_tick or type(physical)~='table'
                or type(physical.time_s)~='number' or physical.time_s~=physical.time_s
                or physical.time_s==math.huge or physical.time_s<=last_time
                or type(calendar_s)~='number' or calendar_s~=calendar_s or calendar_s<0 or calendar_s==math.huge
                or type(resources)~='table' or not whole(resources.used_storage_units)
                or resources.used_storage_units<buffer.count() or type(queues)~='table' then
                return nil,'invalid_or_stale_field_attempt'
            end
            local states={}
            for _,id in ipairs(faces) do
                if not whole(queues[id]) then return nil,'invalid_sensor_queue' end
                states[id]={pending_queue_count=queues[id],sequence_exhausted=next_sequence[id]>max_sequence}
            end
            for id in pairs(queues) do if not states[id] then return nil,'invalid_sensor_queue' end end
            local attempt,why=GSA.bus_observation_clock.reference_attempt(navigation,platform,physical,calendar_s%86400,
                tick,resources,states,occluded,environment)
            if not attempt then return nil,why end
            local rows,reason=GSA.bus_reference_packet.prepare(attempt,calendar_s,next_sequence)
            if not rows then return nil,reason end
            if #rows~=attempt.outcomes.storage_units_used then return nil,'capture_packet_count_mismatch' end
            if #rows>0 then
                -- Original preflight already checked six free units; actual
                -- occupied units are the successfully admitted faces only.
                local count,err=buffer:append_group(rows,6)
                if not count then return nil,err end
                for _,face in ipairs(attempt.outcomes.captured_face_ids) do
                    next_sequence[face]=next_sequence[face]+1
                end
            end
            last_tick,last_time=tick,physical.time_s
            return {source='original_reference_simulation',outcomes=attempt.outcomes,
                sample_count=#rows,storage_units_used=resources.used_storage_units+#rows}
        end,
    }
end
return M
