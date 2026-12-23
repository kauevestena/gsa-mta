-- Original normal-path bus panorama scheduler outcome reducer.
-- Inputs are scheduler states and supplied face observations, not acquired
-- imagery or proof of navigation. Never deduct actual storage or settle a job.
local M={}
GSA.bus_sweep_outcomes=M
local faces={'front','right','back','left','up','down'}
local stops={}
for _,id in ipairs(GSA.bus_lane.required_stop_ids()) do stops[id]=true end

local function whole(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge and n%1==0 and n>=0
end
local function dense_strings(t)
    if type(t)~='table' then return false end
    local n=#t
    for k,v in pairs(t) do
        if not whole(k) or k<1 or k>n or type(v)~='string' or v=='' then return false end
    end
    for i=1,n do if type(t[i])~='string' or t[i]=='' then return false end end
    return true
end

function M.reduce(tick,attempts)
    if not whole(tick) or type(attempts)~='table' then return nil,'invalid_sweep_outcomes' end
    local seen={}
    for _,f in ipairs(faces) do
        seen[f]=true
        local a=attempts[f]
        if type(a)~='table' or type(a.sequence_exhausted)~='boolean' or not whole(a.pending_queue_count) then
            return nil,'invalid_sweep_outcomes'
        end
        -- No supplied image quality is required for a refused scheduler.
        if tick%30==0 and not a.sequence_exhausted and a.pending_queue_count<1 and
            (type(a.quality_passed)~='boolean' or not dense_strings(a.feature_ids)) then
            return nil,'missing_face_outcome'
        end
    end
    for f in pairs(attempts) do if not seen[f] then return nil,'unknown_panorama_face' end end
    local out={captured_face_ids={},quality_passed_face_ids={},reject_reasons={},storage_units_used=0,
        saturated_dropped_count=0,visible_feature_ids={},required_stop_count=0,shutter=false}
    local visible={}
    for _,f in ipairs(faces) do
        local a=attempts[f]
        if tick%30~=0 then out.reject_reasons[f]='off_cadence'
        elseif a.sequence_exhausted then out.reject_reasons[f]='sensor_sequence_exhausted'
        elseif a.pending_queue_count>=1 then
            out.reject_reasons[f]='sensor_queue_saturated'
            out.saturated_dropped_count=out.saturated_dropped_count+1
        else
            out.captured_face_ids[#out.captured_face_ids+1]=f
            out.storage_units_used=out.storage_units_used+1
            if a.quality_passed then
                out.quality_passed_face_ids[#out.quality_passed_face_ids+1]=f
                for _,id in ipairs(a.feature_ids) do visible[id]=true end
            end
        end
    end
    for id in pairs(visible) do
        out.visible_feature_ids[#out.visible_feature_ids+1]=id
        if stops[id] then out.required_stop_count=out.required_stop_count+1 end
    end
    table.sort(out.visible_feature_ids)
    out.shutter=#out.captured_face_ids>0
    return out
end

