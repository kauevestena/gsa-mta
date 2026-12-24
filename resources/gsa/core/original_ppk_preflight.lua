-- Prepared original post-processed PPK preflight and sigma reference, gsa-spec #252 (1538c73cf94f0cf15a1c87e25a1405efb6a95215).
-- No trajectory smoothing, live GNSS fix, interpolation, randomness or career writes.
GSA = GSA or {}
local P = {}
GSA.originalPpkPreflight = P

local function finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
local function openness(n)
    return finite(n) and n>=0 and n<=1
end
local function baseline(n)
    return finite(n)
end
local kinds={Unavailable=true,Autonomous=true,Dgnss=true,RtkFloat=true,RtkFix=true}

function P.reference(input)
    if type(input)~='table' then return nil end
    local samples=input.base_samples_s
    local null=GSA.codec.null
    local available,matches=0,0
    local reason
    if samples==null or (type(samples)=='table' and #samples==0) then
        reason='PPK_BASE_LOG_MISSING'
    elseif type(samples)~='table' or type(input.rover_epochs)~='table' then
        return nil
    else
        for i,t in ipairs(samples) do
            if not finite(t) or (i>1 and t<samples[i-1]) then return nil end
        end
        local first,last=math.huge,-math.huge
        for _,r in ipairs(input.rover_epochs) do
            if type(r)~='table' or not kinds[r.live_solution_kind] or not finite(r.timestamp_s)
                or not openness(r.openness) or not baseline(r.baseline_m)
                or type(r.interpolation_available)~='boolean' then return nil end
            if r.live_solution_kind~='Unavailable' and r.openness>=0.1 then
                available=available+1
                first=math.min(first,r.timestamp_s)
                last=math.max(last,r.timestamp_s)
                if r.interpolation_available and (r.baseline_m<0 or r.baseline_m<=10000) then
                    matches=matches+1
                end
            end
        end
        if available==0 then
            reason='PPK_NO_AVAILABLE_ROVER_EPOCHS'
        elseif matches==0 or samples[1]>first+2 or samples[#samples]<last-2 then
            reason='PPK_BASE_WINDOW_INCOMPATIBLE'
        else
            reason='PPK_RTS_COMPLETED'
        end
    end
    local ok=reason=='PPK_RTS_COMPLETED'
    return {diagnostic_code=reason,succeeded=ok,differential_base_applied=ok,
        live_trajectory_retained_on_failure=not ok,available_epochs_before_preflight=available,
        valid_base_matches_before_preflight=matches}
end

function P.preparedSigma(input)
    if type(input)~='table' or type(input.profile_id)~='string' or not input.profile_id:find('%S')
        or not baseline(input.baseline_m) or input.baseline_m>10000
        or not openness(input.openness) or input.openness<0.1 then return nil end
    local id=input.profile_id
    local phase=id=='gnss_rtk_fix' or id=='gnss_rtk_float' or id=='gnss_ppk'
    return ((phase and 0.03 or 0.35)+0.005*(math.max(0,input.baseline_m)/1000))/math.max(0.5,input.openness)
end
