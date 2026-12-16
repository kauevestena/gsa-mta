-- Identifiable original-map simulation, not a live MTA placement or a
-- protected submission. Optional technical metrics are not a delivery verdict.
GSA = GSA or {}
local R={}
GSA.bus_reference_sweep=R
local Lane,Camera,V,Quality=GSA.bus_lane,GSA.camera,GSA.panoramic_visibility,GSA.panoramic_quality

-- Optional synthetic environment is one explicit row per named camera face.
-- Never silently assign clean glass or zero glare when inputs are absent.
function R.observe(platform,physical,estimated,occluded,environment_by_face)
    if type(physical)~='table' or type(physical.time_s)~='number' or physical.time_s<0
        or physical.time_s~=physical.time_s or physical.time_s==math.huge then
        return nil,'invalid_calendar_time'
    end
    local sec=physical.time_s%86400
    local in_lane,reason=Lane.capture_location(physical.position_enu_m,sec)
    if not in_lane then return nil,reason end
    if type(occluded)~='function' then return nil,'missing_visibility_adapter' end
    if environment_by_face~=nil and type(environment_by_face)~='table' then
        return nil,'invalid_camera_quality_inputs'
    end
    -- Original 10:00–16:00 calendar window is wholly within daylight.
    local rig,err=Camera.panoramic_exposure(platform,physical,estimated,false)
    if not rig then return nil,err end
    local candidates=Lane.reference_stops()
    local faces={}
    for i,face in ipairs(rig.faces) do
        local features,blur=V.evaluate(face,candidates,occluded)
        faces[i]={sensor_id=face.id,features=features,motion_blur_px=blur,
            exposure_s=face.exposure_s,readout_s=face.readout_s,intrinsics=face.intrinsics,
            lever_arm_body_m=face.lever_arm_body_m,sensor_to_body_xyzw=face.sensor_to_body_xyzw}
        if environment_by_face then
            local quality,why=Quality.daylight(blur,#features,environment_by_face[face.id])
            if not quality then return nil,why end
            -- Retain the geometric evidence even if technical quality fails.
            -- The separate stop-bearing fraction still needs these faces.
            faces[i].technical_quality=quality
        end
    end
    return {source='original_reference_simulation',second_of_day=sec,
        estimated_body_pose=rig.estimated_body_pose,faces=faces}
end
