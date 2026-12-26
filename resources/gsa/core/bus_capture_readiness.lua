-- Original HIST-05 preflight, independent from actual capture and settlement.
local R={}
GSA.bus_capture_readiness=R
local lane=GSA.bus_lane
local profiles={car={3600,1600},kombi={3600,4000},pickup={4200,8000},van={5400,16000}}
function R.profile_resources(mode)
    local p=profiles[mode]
    if not p then return nil,'requires_platform' end
    return {autonomy_s=p[1],capacity_units=p[2]}
end
local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end
-- The input is the original simulator's prepared resolved candidate
-- displacement, before later engine contact rollback. It is not native
-- sample-to-sample travel or a live inventory/clock.
function R.mounted_autonomy_step(mode,before,physical_step_s,delta)
    if (mode~='on_foot' and not profiles[mode]) or not finite(before) or before<0
        or not finite(physical_step_s) or physical_step_s<=0 or type(delta)~='table' or #delta~=3
        or not finite(delta[1]) or not finite(delta[2]) or not finite(delta[3]) then
        return nil,'invalid_prepared_autonomy_step'
    end
    local horizontal=math.sqrt(delta[1]*delta[1]+delta[2]*delta[2])
    if not finite(horizontal) then return nil,'invalid_prepared_autonomy_step' end
    if mode=='on_foot' or horizontal<=1e-9 then return before end
    local remaining=math.max(0,before-physical_step_s)
    return remaining<1e-9 and 0 or remaining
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
    local profile=profiles[s.platform]
    local max=profile and profile[2]
    if not max then return false,'requires_platform' end
    local place,why=lane.capture_location(s.position_enu,s.second_of_day)
    if not place then return false,why end
    if not s.observed_navigation then return false,'wait_navigation' end
    if s.gimbalina_fled then return false,'gimbalina_fled' end
    if s.remaining_autonomy_s<=0 then return false,'autonomy_exhausted' end
    if s.used_storage_units+6>max then return false,'virtual_storage_full' end
    return true,'ready',6
end
