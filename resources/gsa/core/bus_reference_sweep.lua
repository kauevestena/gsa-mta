-- Identifiable original-map simulation, not a live MTA placement or a
-- protected submission. Optional technical metrics are not a delivery verdict.
GSA = GSA or {}
local R={}
GSA.bus_reference_sweep=R
local Lane,Camera,V,Quality=GSA.bus_lane,GSA.camera,GSA.panoramic_visibility,GSA.panoramic_quality
local HALF_TURN_SINE=math.sqrt(0.5)
local rig_axes_to_wagon={0,0,HALF_TURN_SINE,HALF_TURN_SINE}

-- Optional synthetic environment is one explicit row per named camera face.
-- Never silently assign clean glass or zero glare when inputs are absent.
local function observe(platform,physical,estimated,sec,occluded,environment_by_face)
    if type(physical)~='table' then return nil,'invalid_panoramic_pose' end
    local in_lane,reason=Lane.capture_location(physical.position_enu_m,sec)
    if not in_lane then return nil,reason end
    if type(occluded)~='function' then return nil,'missing_visibility_adapter' end
    if environment_by_face~=nil and type(environment_by_face)~='table' then
        return nil,'invalid_camera_quality_inputs'
    end
    -- Original 10:00–16:00 calendar window is wholly within daylight.
    local rig,err=Camera.panoramic_exposure(platform,physical,estimated,false)
    if not rig then return nil,err end
    -- Quality inputs belong to this exposure epoch, not to later
    -- mutable state in a scene visibility callback.
    local quality_inputs
    if environment_by_face then
        quality_inputs={}
        for _,face in ipairs(rig.faces) do
            local row=environment_by_face[face.id]
            if type(row)~='table' then return nil,'invalid_camera_quality_inputs' end
            quality_inputs[face.id]={sun_angle_rad=row.sun_angle_rad,
                base_clipping_fraction=row.base_clipping_fraction,lens_obstruction_fraction=row.lens_obstruction_fraction}
            if not Quality.daylight(0,0,quality_inputs[face.id]) then return nil,'invalid_camera_quality_inputs' end
        end
    end
    local candidates=Lane.reference_stops()
    local faces={}
    for i,face in ipairs(rig.faces) do
        local features,blur=V.evaluate(face,candidates,occluded)
        faces[i]={sensor_id=face.id,features=features,motion_blur_px=blur,
            exposure_s=face.exposure_s,readout_s=face.readout_s,intrinsics=face.intrinsics,
            lever_arm_body_m=face.lever_arm_body_m,sensor_to_body_xyzw=face.sensor_to_body_xyzw}
        if quality_inputs then
            local quality,why=Quality.daylight(blur,#features,quality_inputs[face.id])
            if not quality then return nil,why end
            -- Retain the geometric evidence even if technical quality fails.
            -- The separate stop-bearing fraction still needs these faces.
            faces[i].technical_quality=quality
        end
    end
    return {source='original_reference_simulation',second_of_day=sec,
        estimated_body_pose=rig.estimated_body_pose,faces=faces}
end

local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end

-- Preserve old deterministic fixtures, which intentionally used one aligned clock.
function R.observe(platform,physical,estimated,occluded,environment_by_face)
    if type(physical)~='table' or not finite(physical.time_s) or physical.time_s<0 then
        return nil,'invalid_calendar_time'
    end
    return observe(platform,physical,estimated,physical.time_s%86400,occluded,environment_by_face)
end

-- Real-time sensor seconds drive projection; only the scene calendar gates the lane.
function R.observe_at_calendar(platform,physical,estimated,second_of_day,occluded,environment_by_face)
    if not finite(second_of_day) or second_of_day<0 or second_of_day>=86400 then
        return nil,'invalid_calendar_time'
    end
    return observe(platform,physical,estimated,second_of_day,occluded,environment_by_face)
end

-- Instant clear-scene training preview driven by a wagon pose. The
-- zero is relative to this isolated exposure; calendar gating is separate.
-- The default result remains labels only. The explicit practice option
-- also returns ephemeral ideal rays for the angle lesson, never QC or photos.
local function preview_observation(wagon_pose,second_of_day,environment_by_face,physical_time_s)
    if type(wagon_pose)~='table' then return nil,'invalid_panoramic_pose' end
    local position=wagon_pose.position_enu_m
    local wagon_rotation=wagon_pose.body_to_map_xyzw
    if type(wagon_rotation)~='table' or #wagon_rotation~=4 then return nil,'invalid_panoramic_pose' end
    for _,component in ipairs(wagon_rotation) do
        if not finite(component) then return nil,'invalid_panoramic_pose' end
    end
    -- The original roof rig uses +X as forward; native MTA wagon motion
    -- uses +Y. This adapter rotation stays out of the shared rig/estimator.
    local orientation=GSA.science.compose_rotation(wagon_rotation,rig_axes_to_wagon)
    local snapshot={time_s=physical_time_s or 0,position_enu_m=position,body_to_map_xyzw=orientation,
        velocity_enu_mps=wagon_pose.velocity_enu_mps}
    local ideal={position_enu_m=position,body_to_map_xyzw=orientation}
    return R.observe_at_calendar('car',snapshot,ideal,second_of_day,function() return false end,environment_by_face)
end

-- Prepared environmental inputs are deliberately separate from native pose and
-- calendar data. The clear-scene model has no native visibility or image proof.
function R.preview_quality_reference(wagon_pose,second_of_day,environment_by_face,physical_time_s)
    if type(environment_by_face)~='table' then return nil,'invalid_camera_quality_inputs' end
    if physical_time_s~=nil and (not finite(physical_time_s) or physical_time_s<0) then return nil,'invalid_reference_time' end
    return preview_observation(wagon_pose,second_of_day,environment_by_face,physical_time_s)
end

function R.preview_clear_reference(wagon_pose,second_of_day,include_practice_rays)
    local simulated,reason=preview_observation(wagon_pose,second_of_day,nil)
    if not simulated then return nil,reason end
    local labels={}
    local rays=include_practice_rays and {} or nil
    local body=simulated.estimated_body_pose
    for _,face in ipairs(simulated.faces) do
        for _,feature in ipairs(face.features) do
            labels[#labels+1]={target_id=feature.target_id,face_id=face.sensor_id}
            if rays then
                local ray=Camera.map_ray(face.intrinsics,feature.center_px,{
                    trajectory={body},estimated_time_offset_s=0,
                    lever_arm_body_m=face.lever_arm_body_m,
                    sensor_to_body_xyzw=face.sensor_to_body_xyzw,
                },body.time_s)
                if ray then
                    local bucket=rays[feature.target_id] or {}
                    bucket[#bucket+1]=ray
                    rays[feature.target_id]=bucket
                end
            end
        end
    end
    return labels,nil,rays
end

-- Ideal, clear-scene geometry only. Reuse the shared solver's unrounded
-- acute-angle and forward-intersection gates, not a new degree cutoff.
function R.practice_pair_angle(a,b)
    local best,rejections=nil,{}
    for _,first in ipairs(a or {}) do
        for _,second in ipairs(b or {}) do
            local result,reason=Camera.triangulate(first,second)
            if result then
                if not best or result.convergence_rad>best then best=result.convergence_rad end
            elseif reason then
                rejections[reason]=true
            end
        end
    end
    if best then return math.deg(best) end
    -- A pair with forward-geometry failure already passed the angle gate.
    -- Keep the diagnostic stable regardless of panorama face iteration order.
    for _,reason in ipairs({'behind_ray','insufficient_parallax','coincident_views'}) do
        if rejections[reason] then return nil,reason end
    end
    return nil,'missing_usable_reference_rays'
end

local function vector3(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

local function rotation(q)
    return type(q)=='table' and #q==4 and finite(q[1]) and finite(q[2]) and finite(q[3]) and finite(q[4])
        and math.abs(q[1]^2+q[2]^2+q[3]^2+q[4]^2-1)<=1e-6
end

-- Build a reference reconstruction ray from a measured pixel, estimated
-- navigation and estimated fixed mount only. Scene points and camera truth
-- are not inputs; this is not a native acquisition or an Office verdict.
function R.estimated_ray(observation,sensor_id,target_id)
    if type(observation)~='table' or observation.source~='original_reference_simulation'
        or type(observation.estimated_body_pose)~='table' or type(observation.faces)~='table'
        or type(sensor_id)~='string' or type(target_id)~='string' then
        return nil,'invalid_reference_observation'
    end
    local body=observation.estimated_body_pose
    if not finite(body.time_s) or body.time_s<0 or not vector3(body.position_enu_m)
        or not rotation(body.body_to_map_xyzw) then return nil,'invalid_estimated_reference_pose' end
    for _,face in ipairs(observation.faces) do
        if type(face)=='table' and face.sensor_id==sensor_id then
            if type(face.technical_quality)~='table' or face.technical_quality.passed~=true then
                return nil,'reference_capture_quality_rejected'
            end
            if type(face.features)~='table' or not vector3(face.lever_arm_body_m)
                or not rotation(face.sensor_to_body_xyzw) then return nil,'invalid_reference_face' end
            for _,feature in ipairs(face.features) do
                if type(feature)=='table' and feature.target_id==target_id then
                    return Camera.map_ray(face.intrinsics,feature.center_px,{
                        trajectory={body},estimated_time_offset_s=0,
                        lever_arm_body_m=face.lever_arm_body_m,
                        sensor_to_body_xyzw=face.sensor_to_body_xyzw,
                    },body.time_s)
                end
            end
            return nil,'reference_target_not_observed'
        end
    end
    return nil,'unknown_reference_face'
end

-- A separate read-only representation of one modeled observed face. Keep
-- failed quality faces and empty faces representable; no receipt is issued.
function R.render_reference_thumbnail(observation,sensor_id)
    if type(observation)~='table' or observation.source~='original_reference_simulation'
        or not finite(observation.second_of_day) or not Lane.is_open(observation.second_of_day)
        or type(observation.faces)~='table' or type(sensor_id)~='string' then
        return nil,'invalid_reference_observation'
    end
    for _,face in ipairs(observation.faces) do
        if type(face)=='table' and face.sensor_id==sensor_id then
            return GSA.bus_reference_thumbnail.rasterize(face.intrinsics,face.features)
        end
    end
    return nil,'unknown_reference_face'
end
