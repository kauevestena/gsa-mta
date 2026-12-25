-- Prepared reference packet only. No native shutter, sequence allocation,
-- vehicle storage, protection, masking authorization or settlement.
local M={}
GSA.bus_reference_packet=M
local J=GSA.codec
local order={front=1,right=2,back=3,left=4,up=5,down=6}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function stamp(n)return finite(n) and n>=0 end
local function integer(n)return stamp(n) and n%1==0 and n<=9007199254740991 end
local function array(v)
    if type(v)~='table' or v==J.null or v==J.empty_object then return false end
    local n=#v
    for k in pairs(v) do if not integer(k) or k<1 or k>n then return false end end
    for i=1,n do if v[i]==nil then return false end end
    return true
end
local function vector(v,n)
    if not array(v) or #v~=n then return false end
    for _,x in ipairs(v) do if not finite(x) then return false end end
    return true
end
local function rotation(v)
    return vector(v,4) and math.abs(v[1]^2+v[2]^2+v[3]^2+v[4]^2-1)<=1e-6
end
local function copied(v)
    return J.decode(J.encode(v))
end
local function scalar_unit(n)return finite(n) and n>=0 and n<=1 end
local function quality(face)
    local q=face.technical_quality
    if not stamp(face.motion_blur_px) or not stamp(face.exposure_s) or not stamp(face.readout_s)
        or not scalar_unit(q.clipping_fraction) or not scalar_unit(q.lens_obstruction_fraction)
        or not stamp(q.noise_sigma_px) then return nil end
    local out={exposure_s=face.exposure_s,motion_blur_px=face.motion_blur_px,
        clipping_fraction=q.clipping_fraction,lens_obstruction_fraction=q.lens_obstruction_fraction,
        noise_sigma_px=q.noise_sigma_px}
    for _,flag in ipairs({'motion_blur_exceeded','clipping_exceeded','lens_obstruction_exceeded',
        'insufficient_visible_features','passed'}) do
        if type(q[flag])~='boolean' then return nil end
        out[flag]=q[flag]
    end
    return out
end
local function intrinsics(k)
    if type(k)~='table' or k.width~=k.height or (k.width~=512 and k.width~=1024)
        or not finite(k.fx) or k.fx<=0 or not finite(k.fy) or k.fy<=0
        or not finite(k.cx) or not finite(k.cy) or not finite(k.k1 or 0) or not finite(k.k2 or 0) then return nil end
    return {width=k.width,height=k.height,fx=k.fx,fy=k.fy,cx=k.cx,cy=k.cy,k1=k.k1 or 0,k2=k.k2 or 0}
end
local function feature_valid(f)
    return type(f)=='table' and type(f.target_id)=='string' and f.target_id~=''
        and type(f.object_class)=='string' and f.object_class~='' and vector(f.center_px,2)
        and vector(f.bounds_px,4) and stamp(f.min_projected_dimension_px)
        and integer(f.visible_sample_rays) and integer(f.total_sample_rays) and f.visible_sample_rays<=f.total_sample_rays
        and stamp(f.rolling_shutter_shift_px)
end

function M.identity(source)
    if type(source)~='table' or not stamp(source.calendar_time_s) or not stamp(source.second_of_day)
        or source.second_of_day>=86400 or not array(source.captured) or #source.captured>6 then
        return nil,'invalid_reference_packet'
    end
    local calendar=source.calendar_time_s
    local sec=source.second_of_day
    if math.abs(calendar%86400-sec)>1e-6 then return nil,'reference_calendar_mismatch' end
    if not GSA.bus_lane.is_open(sec) or not GSA.bus_lane.is_open(calendar%86400) then
        return nil,'reference_calendar_closed'
    end
    if #source.captured==0 then return {} end
    if not stamp(source.physical_navigation_time_s) then return nil,'invalid_reference_navigation_time' end
    local previous=0
    local rows={}
    for _,face in ipairs(source.captured) do
        if type(face)~='table' or not order[face.face] or order[face.face]<=previous
            or not integer(face.sequence) or type(face.quality_pass)~='boolean' then
            return nil,'invalid_reference_face_identity'
        end
        previous=order[face.face]
        local sensor='camera-360-'..face.face
        rows[#rows+1]={sample_id=sensor..'_'..string.format('%06.0f',face.sequence),
            sensor_id=sensor,sequence=face.sequence,timestamp_s=calendar,
            estimated_pose_calendar_s=calendar,navigation_source_time_s=source.physical_navigation_time_s,
            quality_pass=face.quality_pass}
    end
    return rows
end

local alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function b64(raw)
    local parts={}
    for i=1,#raw,3 do
        local a,b,c=raw:byte(i,i+2)
        local n=a*65536+(b or 0)*256+(c or 0)
        local function digit(x) return alphabet:sub(x+1,x+1) end
        parts[#parts+1]=digit(math.floor(n/262144))..digit(math.floor(n/4096)%64)..
            (b and digit(math.floor(n/64)%64) or '=')..(c and digit(n%64) or '=')
    end
    return table.concat(parts)
end

function M.prepare(attempt,calendar_time_s,sequences)
    if type(attempt)~='table' or attempt.source~='original_reference_simulation'
        or type(attempt.outcomes)~='table' or not array(attempt.outcomes.captured_face_ids)
        or not array(attempt.outcomes.quality_passed_face_ids) or not array(attempt.faces)
        or #attempt.faces~=#attempt.outcomes.captured_face_ids
        or attempt.outcomes.storage_units_used~=#attempt.faces
        or attempt.outcomes.shutter~=(#attempt.faces>0)
        or type(sequences)~='table' then return nil,'invalid_reference_attempt' end
    local nav=attempt.estimated_body_pose
    if #attempt.faces>0 and (type(nav)~='table' or not stamp(nav.time_s)
        or not vector(nav.position_enu_m,3) or not rotation(nav.body_to_map_xyzw)) then
        return nil,'invalid_reference_pose'
    end
    local passed={}
    for _,face in ipairs(attempt.outcomes.quality_passed_face_ids) do
        if not order[face] or passed[face] then return nil,'invalid_reference_attempt' end
        passed[face]=true
    end
    local capture={}
    for i,face in ipairs(attempt.faces) do
        local id=attempt.outcomes.captured_face_ids[i]
        if not order[id] or type(face)~='table' or face.sensor_id~='camera-360-'..id
            or type(face.technical_quality)~='table' or type(face.technical_quality.passed)~='boolean'
            or face.technical_quality.passed~=(passed[id]==true)
            or not vector(face.lever_arm_body_m,3) or not rotation(face.sensor_to_body_xyzw)
            or not array(face.features) then return nil,'invalid_reference_attempt' end
        passed[id]=nil
        capture[i]={face=id,sequence=sequences[id],quality_pass=face.technical_quality.passed}
    end
    if next(passed)~=nil then return nil,'invalid_reference_attempt' end
    local rows,why=M.identity({calendar_time_s=calendar_time_s,second_of_day=attempt.second_of_day,
        physical_navigation_time_s=nav and nav.time_s,captured=capture})
    if not rows then return nil,why end
    for i,row in ipairs(rows) do
        local face=attempt.faces[i]
        local bytes,reason=GSA.bus_reference_sweep.render_reference_thumbnail(attempt,face.sensor_id)
        if not bytes then return nil,reason end
        local q,k=quality(face),intrinsics(face.intrinsics)
        if not q or not k then return nil,'invalid_reference_camera_fields' end
        local features={}
        for _,f in ipairs(face.features) do
            if not feature_valid(f) then return nil,'invalid_reference_feature_fields' end
            -- Retain declared 2D observation fields, never truth-like fields
            -- from an injected reference object or a confirmation flag.
            features[#features+1]={target_id=f.target_id,object_class=f.object_class,
                center_px=copied(f.center_px),bounds_px=copied(f.bounds_px),
                min_projected_dimension_px=f.min_projected_dimension_px,
                visible_sample_rays=f.visible_sample_rays,total_sample_rays=f.total_sample_rays,
                rolling_shutter_shift_px=f.rolling_shutter_shift_px,requires_privacy_review=false}
        end
        row.source='original_reference_simulation'
        -- The protected Office selection consumes top-level photo evidence.
        -- Keep one canonical feature/mask list, not an independent nested copy.
        row.observed_features=features
        row.privacy_masks={}
        row.camera_packet={estimated_pose={time_s=calendar_time_s,position_enu_m=copied(nav.position_enu_m),
            body_to_map_xyzw=copied(nav.body_to_map_xyzw)},
            mount_estimate={lever_arm_body_m=copied(face.lever_arm_body_m),
                sensor_to_body_xyzw=copied(face.sensor_to_body_xyzw),estimated_time_offset_s=0},
            intrinsics=k,quality=q,
            motion_blur_px=face.motion_blur_px,exposure_s=face.exposure_s,thumbnail_rgb_base64=b64(bytes),thumbnail={width=256,height=144,format='rgb8',full_texture_persisted=false}}
    end
    return rows
end

-- Read-only packet diagnostic for an already committed prepared attempt.
-- Use temporary ordinals to exercise the real packet author internally,
-- but deliberately omit row IDs, payload bytes and custody fields from
-- the returned summary: it cannot be passed as a field photo.
function M.preview(attempt,calendar_time_s,practice_ordinal)
    if not integer(practice_ordinal) then return nil,'invalid_practice_ordinal' end
    local sequences={}
    for face in pairs(order) do sequences[face]=practice_ordinal end
    local rows,why=M.prepare(attempt,calendar_time_s,sequences)
    if not rows then return nil,why end
    local result={source='prepared_packet_diagnostic_not_photo_or_receipt',
        practice_ordinal=practice_ordinal,face_count=#rows,raw_rgb_bytes=0,encoded_rgb_bytes=0,faces={}}
    for _,row in ipairs(rows) do
        local packet=row.camera_packet
        local thumbnail=packet.thumbnail
        local raw=thumbnail.width*thumbnail.height*3
        local encoded=#packet.thumbnail_rgb_base64
        if encoded~=4*math.ceil(raw/3) then return nil,'invalid_reference_thumbnail_length' end
        result.raw_rgb_bytes=result.raw_rgb_bytes+raw
        result.encoded_rgb_bytes=result.encoded_rgb_bytes+encoded
        result.faces[#result.faces+1]={sensor_id=row.sensor_id,quality_pass=row.quality_pass,
            feature_count=#row.observed_features,calendar_time_s=row.timestamp_s,
            navigation_source_time_s=row.navigation_source_time_s,
            width=thumbnail.width,height=thumbnail.height,format=thumbnail.format,
            full_texture_persisted=thumbnail.full_texture_persisted}
    end
    return result
end

return M
