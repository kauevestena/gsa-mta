-- Prepared complementary attitude eligibility only; no live attitude or quaternion update.
GSA=GSA or {}
local A={}
GSA.originalAttitudeGateReference=A
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
local function wrap(x)
    local w=math.fmod(x,360)
    if w>=180 then w=w-360 end
    if w< -180 then w=w+360 end
    return w
end
function A.evaluate(r)
    if type(r)~='table' or not finite(r.dt_s) or r.dt_s<=0
        or type(r.stationary_flag)~='boolean' or not finite(r.observed_specific_force_norm_m_s2)
        or r.observed_specific_force_norm_m_s2<0 or not finite(r.prepared_forward_horiz_len)
        or r.prepared_forward_horiz_len<0 or r.prepared_forward_horiz_len>1 then return nil end
    local heading=r.observed_heading_deg
    if heading~=GSA.codec.null and heading~=nil and not finite(heading) then return nil end
    local gain=1-math.exp(-r.dt_s/2)
    local force=r.observed_specific_force_norm_m_s2
    local gravity=r.stationary_flag and force>.001 and math.abs(force-9.80665)<.1
    local yaw=finite(heading) and r.prepared_forward_horiz_len>1e-6
    local error,correction=GSA.codec.null,GSA.codec.null
    if yaw then
        if not finite(r.prepared_estimated_yaw_deg) then return nil end
        error=wrap(heading-r.prepared_estimated_yaw_deg)
        correction=gain*error
    end
    return {gain=gain,gravity_eligible=gravity,yaw_eligible=yaw,wrapped_yaw_error_deg=error,
        prepared_yaw_correction_deg=correction}
end
