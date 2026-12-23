-- Original HIST-05 preflight, independent from actual capture and settlement.
local R={}
GSA.bus_capture_readiness=R
local lane=GSA.bus_lane
local capacity={car=1600,kombi=4000,pickup=8000,van=16000}
local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end
function R.check(s)
    if type(s)~='table' or type(s.platform)~='string' or
        type(s.observed_navigation)~='boolean' or type(s.gimbalina_fled)~='boolean' or
        not finite(s.remaining_autonomy_s) or s.remaining_autonomy_s<0 or
        not finite(s.used_storage_units) or s.used_storage_units<0 or s.used_storage_units%1~=0 or
        type(s.position_enu)~='table' or #s.position_enu~=3 or
        not finite(s.position_enu[1]) or not finite(s.position_enu[2]) or not finite(s.position_enu[3]) or
        not finite(s.second_of_day) or s.second_of_day<0 or s.second_of_day>=86400 then
        return nil,'invalid_capture_readiness'
    end
    local max=capacity[s.platform]
    if not max then return false,'requires_platform' end
    local place,why=lane.capture_location(s.position_enu,s.second_of_day)
    if not place then return false,why end
    if not s.observed_navigation then return false,'wait_navigation' end
    if s.gimbalina_fled then return false,'gimbalina_fled' end
    if s.remaining_autonomy_s<=0 then return false,'autonomy_exhausted' end
    if s.used_storage_units+6>max then return false,'virtual_storage_full' end
    return true,'ready',6
end
