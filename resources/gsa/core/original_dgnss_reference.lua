-- Original core DGNSS prepared reference, gsa-spec 28ce16f91cef07e3ef1259041a1be9975733a379.
-- Pure reference only: no ledger, installed base, live observation or mission mutation.
GSA = GSA or {}
local D = {}
GSA.originalDgnssReference = D

local function finite(n)
    return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge
end
local function openness(n)
    return finite(n) and n>=0 and n<=1
end
local function coords(n)
    return finite(n) and n>=0 and n<=2147483647 and n==math.floor(n)
end

function D.freshRental(input)
    if type(input)~='table' or type(input.calm)~='boolean'
        or type(input.apply_calm_subsidy)~='boolean' or not coords(input.balance_coords)
        or not openness(input.minimum_openness) then return nil end
    local fee=(input.calm and input.apply_calm_subsidy and input.balance_coords<50) and 0 or 20
    local reason=GSA.codec.null
    if input.minimum_openness<0.8 then
        reason='gnss.dgnss.base_unavailable'
    elseif input.balance_coords<fee then
        reason='ledger.error.insufficient_funds'
    end
    local ok=reason==GSA.codec.null
    return {effective_fee_coords=fee,succeeded=ok,reason_key=reason,
        balance_after_reference=input.balance_coords-(ok and fee or 0),base_spec_returned=ok}
end

function D.recordingEligible(mark,input)
    if type(mark)~='table' or type(input)~='table'
        or not finite(mark.window_start_s) or not finite(mark.window_end_s)
        or mark.window_start_s>mark.window_end_s or not finite(input.timestamp_s)
        or not openness(input.base_openness) or not openness(input.mark_minimum_openness)
        or type(input.observation_available)~='boolean'
        or type(input.measured_position_present)~='boolean' then return nil end
    return input.timestamp_s>=mark.window_start_s and input.timestamp_s<=mark.window_end_s
        and input.base_openness>=math.max(0.8,input.mark_minimum_openness)
        and input.observation_available and input.measured_position_present
end

function D.correction(known,measured)
    if type(known)~='table' or type(measured)~='table' or #known~=3 or #measured~=3 then return nil end
    local result={}
    for i=1,3 do
        if not finite(known[i]) or not finite(measured[i]) then return nil end
        result[i]=known[i]-measured[i]
        if not finite(result[i]) then return nil end
    end
    return result
end
