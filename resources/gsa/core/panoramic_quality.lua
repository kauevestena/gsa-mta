-- Technical camera diagnostics only. Original CameraExposureMetrics and
-- Panoramic360CameraRig use these default limits; product, review and privacy
-- checks belong to the Office and are not represented here.
GSA = GSA or {}
local P={}
GSA.panoramic_quality=P

local glare_threshold=math.pi/18
local function in_range(value,min,max)
    return type(value)=='number' and value==value and value>=min and value<=max
end

function P.daylight(blur,visible_count,environment)
    if not in_range(blur,0,math.huge) or blur==math.huge
        or not in_range(visible_count,0,math.huge) or visible_count==math.huge
        or visible_count%1~=0 or type(environment)~='table'
        or not in_range(environment.sun_angle_rad,0,math.pi)
        or not in_range(environment.base_clipping_fraction,0,1)
        or not in_range(environment.lens_obstruction_fraction,0,1) then
        return nil,'invalid_camera_quality_inputs'
    end
    local glare=0
    if environment.sun_angle_rad<glare_threshold then
        glare=0.45*(1-environment.sun_angle_rad/glare_threshold)
    end
    local clipping=math.min(1,environment.base_clipping_fraction+glare)
    local lens=environment.lens_obstruction_fraction
    local blur_exceeded=blur>3.0
    local clipping_exceeded=clipping>0.20
    local lens_exceeded=lens>0.20
    local no_features=visible_count==0
    return {clipping_fraction=clipping,lens_obstruction_fraction=lens,noise_sigma_px=0.5,
        motion_blur_exceeded=blur_exceeded,clipping_exceeded=clipping_exceeded,
        lens_obstruction_exceeded=lens_exceeded,insufficient_visible_features=no_features,
        passed=not (blur_exceeded or clipping_exceeded or lens_exceeded or no_features)}
end
