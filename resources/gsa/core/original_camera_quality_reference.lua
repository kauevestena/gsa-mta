-- Prepared original initial camera quality metrics; no live photo or mission state.
GSA=GSA or {}
local A={}
GSA.originalCameraQualityReference=A
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
function A.evaluate(c)
    if type(c)~='table' or type(c.is_night)~='boolean' then return nil end
    for _,k in ipairs({'sun_angle_deg','base_clipping_fraction','lens_obstruction_fraction','prepared_max_blur_px','visible_feature_count'}) do
        if not finite(c[k]) then return nil end
    end
    if c.sun_angle_deg<0 or c.sun_angle_deg>180 or c.base_clipping_fraction<0 or c.base_clipping_fraction>1
        or c.lens_obstruction_fraction<0 or c.lens_obstruction_fraction>1 or c.prepared_max_blur_px<0
        or c.visible_feature_count%1~=0 then return nil end
    local theta,limit=c.sun_angle_deg*math.pi/180,10*math.pi/180
    local glare=theta<limit and .45*(1-theta/limit) or 0
    local clipping=math.max(0,math.min(1,c.base_clipping_fraction+glare))
    local blur,lens=c.prepared_max_blur_px,c.lens_obstruction_fraction
    local blur_exceeded,clipping_exceeded,lens_exceeded=blur>3,clipping>.2,lens>.2
    local insufficient=c.visible_feature_count<=0
    return {exposure_s=c.is_night and 1/60 or 1/500,motion_blur_px=blur,clipping_fraction=clipping,
        lens_obstruction_fraction=lens,noise_sigma_px=c.is_night and 1.5 or .5,
        blur_exceeded=blur_exceeded,clipping_exceeded=clipping_exceeded,lens_obstruction_exceeded=lens_exceeded,
        insufficient_visible_features=insufficient,passed=not (blur_exceeded or clipping_exceeded or lens_exceeded or insufficient)}
end
