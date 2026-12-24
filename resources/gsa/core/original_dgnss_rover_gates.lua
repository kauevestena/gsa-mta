-- Prepared original post-processed DGNSS rover gates, source-pinned by gsa-spec #251 (16985cebbd4516a974f909211851d7d1da5efdd8).
-- No live interpolation, RNG, correction of actual observations, ledger or mission state.
GSA = GSA or {}
local R = {}
GSA.originalDgnssRoverGates = R

local function finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
local function vector(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

function R.preparedGate(mark,logMarkId,input)
    if type(mark)~='table' or type(mark.mark_id)~='string' or mark.mark_id=='' or type(logMarkId)~='string' then return nil end
    -- Original validates mark identity before even checking rover availability.
    if mark.mark_id~=logMarkId then return nil,'mark_id_mismatch' end
    if type(input)~='table' or not finite(mark.window_start_s) or not finite(mark.window_end_s)
        or mark.window_start_s>mark.window_end_s or not finite(input.timestamp_s)
        or type(input.rover_available)~='boolean' or type(input.rover_position_present)~='boolean'
        or type(input.base_interpolation_available)~='boolean' then return nil end
    local baseline,sigma=0,0
    local reason=GSA.codec.null
    if not input.rover_available or not input.rover_position_present then
        reason='gnss.dgnss.rover_unavailable'
    else
        local p=input.measured_offset_from_known_base_enu
        if not vector(p) then return nil end
        baseline=math.sqrt(p[1]*p[1]+p[2]*p[2])
        sigma=0.02*(baseline/1000)
        if not finite(baseline) or not finite(sigma) then return nil end
        if input.timestamp_s<mark.window_start_s or input.timestamp_s>mark.window_end_s then
            reason='gnss.dgnss.outside_operating_window'
        elseif not input.base_interpolation_available then
            reason='gnss.dgnss.base_unavailable'
        elseif baseline>10000 then
            reason='gnss.dgnss.excessive_baseline_decorrelation'
        end
    end
    local ok=reason==GSA.codec.null
    return {baseline_m=baseline,residual_sigma_m=sigma,differential_applied=ok,
        fallback_reason_key=reason,original_observation_retained=not ok}
end

function R.zeroHorizontalExample(mark,measured,correction)
    if not vector(mark) or not vector(measured) or not vector(correction)
        or mark[1]~=measured[1] or mark[2]~=measured[2] then return nil end
    local result={}
    for i=1,3 do
        result[i]=measured[i]+correction[i]
        if not finite(result[i]) then return nil end
    end
    return result
end
