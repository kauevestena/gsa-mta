-- Prepared original synthesis gates only; no geometry, raycast, photo or truth output.
GSA=GSA or {}
local A={}
GSA.originalCameraVisibilityReference=A
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
function A.evaluate(c)
    if type(c)~='table' then return nil end
    for _,k in ipairs({'ground','center_projection_visible','all_corners_depth_gt_005','privacy_review'}) do
        if type(c[k])~='boolean' then return nil end
    end
    for _,k in ipairs({'center_camera_depth_m','unoccluded_visible_rays','unclipped_width_px','unclipped_height_px'}) do
        if not finite(c[k]) then return nil end
    end
    local rays=c.unoccluded_visible_rays
    if rays<0 or rays>5 or rays%1~=0 or c.unclipped_width_px<0 or c.unclipped_height_px<0 then return nil end
    local minimum=math.min(c.unclipped_width_px,c.unclipped_height_px)
    local accepted=not c.ground and c.center_camera_depth_m>0 and c.center_camera_depth_m<=100
        and c.center_projection_visible and rays>=3 and c.all_corners_depth_gt_005 and minimum>=16
    return {accepted=accepted,observed_feature=accepted and {
        visible_sample_rays=rays,total_sample_rays=5,min_projected_dimension_px=minimum,
        requires_privacy_review=c.privacy_review} or GSA.codec.null}
end
