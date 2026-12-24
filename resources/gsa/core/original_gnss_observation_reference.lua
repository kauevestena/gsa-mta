-- Original prepared GNSS observation synthesis, not live positioning or RTK state.
GSA=GSA or {}
local G={}
GSA.originalGnssObservationReference=G
local sigma_by_profile={gnss_cellphone=3,gnss_navigation=1.5,gnss_dgnss=.5,gnss_rtk_float=.15,gnss_rtk_fix=.03}
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
local function vector(a)
    if type(a)~='table' or #a~=3 then return false end
    for i=1,3 do if not finite(a[i]) then return false end end
    return true
end
function G.observe_prepared(r)
    if type(r)~='table' or not sigma_by_profile[r.profile] or not finite(r.openness)
        or r.openness<0 or r.openness>1 or type(r.signal_available)~='boolean'
        or not vector(r.prepared_truth_enu_m) or not vector(r.prepared_common_error_enu_m)
        or not vector(r.prepared_local_multipath_enu_m) or r.prepared_local_multipath_enu_m[3]~=0 then return nil end
    local dop=r.dop_override
    if dop==GSA.codec.null or dop==nil then dop=1+4*(1-r.openness) end
    if not finite(dop) or dop<1 then return nil end
    local sigma=sigma_by_profile[r.profile]*dop
    if not finite(sigma) then return nil end
    if not r.signal_available or r.openness<.1 then
        return {kind='unavailable',dop=dop,independent_sigma_m=GSA.codec.null,measured_enu_m=GSA.codec.null,draws_consumed=0}
    end
    if not vector(r.prepared_independent_normal_draws) then return nil end
    local p={}
    for i=1,3 do
        p[i]=r.prepared_truth_enu_m[i]+r.prepared_common_error_enu_m[i]+r.prepared_local_multipath_enu_m[i]+sigma*r.prepared_independent_normal_draws[i]
        if not finite(p[i]) then return nil end
    end
    return {kind='autonomous',dop=dop,independent_sigma_m=sigma,measured_enu_m=p,draws_consumed=3}
end
