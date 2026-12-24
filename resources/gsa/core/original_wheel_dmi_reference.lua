-- Prepared original wheel DMI observation reference only; no live vehicle or truth access.
GSA=GSA or {}
local W={}
GSA.originalWheelDmiReference=W
local function finite(x)
    return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge
end
function W.observe_prepared(input)
    if type(input)~='table' then return nil end
    for _,key in ipairs({'prepared_true_speed_m_s','prepared_scale_error','requested_slip_fraction','prepared_standard_normal_draw'}) do
        if not finite(input[key]) then return nil end
    end
    if math.abs(input.prepared_scale_error)>.25 or input.requested_slip_fraction<0
        or type(input.wet_road)~='boolean' or type(input.wet_lockup)~='boolean'
        or (input.wet_lockup and not input.wet_road) then return nil end
    local slip=input.wet_road and math.min(.2,input.requested_slip_fraction) or 0
    local wheel=input.wet_lockup and 0 or input.prepared_true_speed_m_s*(1+input.prepared_scale_error)*(1-slip)+.02*input.prepared_standard_normal_draw
    if not finite(wheel) then return nil end
    local sigma=input.wet_road and .10 or .02
    return {measured_speed_m_s=wheel,longitudinal_sigma_m_s=sigma,longitudinal_variance_m2_s2=sigma*sigma,
        nominal_scale_factor=1,wet_variance_inflated=input.wet_road}
end
