-- Synthetic Avenue Traffic Signs survey. Only published controls enter the scale fit.
local S, P, C, Q, B, J = GSA.science, GSA.platform, GSA.camera, GSA.quality, GSA.story_bundle, GSA.codec
local A = {contract_id = 'contract_hist_04', target_count = 12, spacing = 18, capture_limit = 100}
GSA.signs = A

local lens = GSA.facades.lenses[GSA.facades.standard].intrinsics
local mount = {lever = {0, 0, 1.1}, yaw = 0}
local last_control = A.target_count + 1

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function vector(value)
    return type(value) == 'table' and #value == 3 and finite(value[1]) and finite(value[2]) and finite(value[3])
end

local function is_control(index)
    return index == 0 or index == last_control
end

local function target(index)
    return {index * A.spacing, 5 + (index % 3) * 0.30, is_control(index) and 1.6 or 2.5}
end

local function feature_id(index)
    if is_control(index) then return index == 0 and 'control_west' or 'control_east' end
    return string.format('sign_%02d', index)
end

-- The public capture position shown by the route; this is not a sign/check reference.
local function published_view(survey, index, side)
    return {position = S.add(survey.anchor, {index * A.spacing + (side == 'west' and -3 or 3), 0, 0}),
        side = side, feature_id = feature_id(index)}
end

local function station(position)
    local index = math.floor(position[1] / A.spacing + 0.5)
    local offset = position[1] - index * A.spacing
    if index >= 0 and index <= last_control and math.abs(offset) >= 1.5 and math.abs(offset) <= 4
        and math.abs(position[2]) <= 1 and math.abs(position[3]) <= 1.5 then
        return index, offset < 0 and 'west' or 'east'
    end
end

-- Published camera station centers only. No target/check truth or scene validation.
function A.public_site_span()
    return {count=(last_control+1)*2,east_min=-3,east_max=last_control*A.spacing+3,north_min=0,north_max=0}
end

function A.new(anchor, dimension, interior)
    return {schema_version = 1, anchor = anchor, dimension = dimension, interior = interior, exposures = {}}
end

function A.restore(survey)
    assert(type(survey) == 'table' and survey.schema_version == 1 and vector(survey.anchor)
        and finite(survey.dimension) and finite(survey.interior) and type(survey.exposures) == 'table'
        and #survey.exposures <= A.capture_limit, 'Invalid sign survey')
    local reviewed = survey.redacted_through or 0
    assert(finite(reviewed) and reviewed % 1 == 0 and reviewed >= 0 and reviewed <= #survey.exposures,
        'Invalid sign review')
    local count = 0
    for index, shot in pairs(survey.exposures) do
        assert(type(index) == 'number' and index >= 1 and index % 1 == 0 and index <= #survey.exposures
            and type(shot) == 'table' and vector(shot.position) and vector(shot.velocity)
            and station(shot.position), 'Invalid sign exposure')
        count = count + 1
    end
    assert(count == #survey.exposures, 'Missing sign exposure')
    return survey
end

local function observe(shot)
    local index, side = station(shot.position)
    local frame = {index = index, side = side, feature_id = feature_id(index)}
    local pose = P.pose(shot.position, 0, mount)
    local point = target(index)
    local pixel, reason = P.project(lens, pose, point)
    if not pixel then frame.reason = reason; return frame end
    -- A near-normal view of the virtual reflective face is illegible.
    local offset = S.sub(point, pose.origin)
    if not is_control(index) and math.abs(offset[1]) < 0.42 * math.abs(offset[2]) then
        frame.reason = 'glare'
        return frame
    end
    if Q.blur(lens, pose, point, shot.velocity) > Q.max_blur_px then
        frame.reason = 'motion_blur'
        return frame
    end
    -- Uniform scale and translation model a biased synthetic trajectory. Image
    -- rays come from measured pixels and the estimated pose alone.
    local estimated = {heading = pose.heading,
        origin = S.add(S.scale(pose.origin, 1.02), {0.25, -0.35, 0.12})}
    frame.ray = P.ray(lens, estimated, pixel)
    if frame.ray then
        frame.pixel, frame.cell_pixels = pixel, {}
        for _, corner in ipairs({{-0.35,0,-0.30},{0.35,0,-0.30},{0.35,0,0.30},{-0.35,0,0.30}}) do
            local measured = P.project(lens, pose, S.add(point, corner))
            if measured then frame.cell_pixels[#frame.cell_pixels + 1] = measured end
        end
    end
    return frame
end

function A.capture(survey, xyz, velocity)
    if not vector(xyz) or not vector(velocity) then return nil, 'frame_unavailable' end
    local position = S.sub(xyz, survey.anchor)
    if not station(position) then return nil, 'outside_station' end
    if #survey.exposures >= A.capture_limit then return nil, 'capture_limit' end
    local shot = {position = position, velocity = velocity}
    survey.exposures[#survey.exposures + 1] = shot
    local frame = observe(shot)
    if frame.reason == 'glare' then frame.retake = published_view(survey, frame.index, frame.side) end
    return frame
end

local function horizontal(a, b)
    local delta = S.sub(b, a)
    return math.sqrt(delta[1]^2 + delta[2]^2)
end

local function process(survey)
    local frames, paired, points = {}, {}, {}
    local usable, count = 0, 0
    for sequence, shot in ipairs(survey.exposures) do
        local frame = observe(shot)
        frames[sequence] = frame
        if not is_control(frame.index) then
            count = count + 1
            if frame.ray then usable = usable + 1 end
        end
        if frame.ray then
            paired[frame.index] = paired[frame.index] or {}
            paired[frame.index][frame.side] = frame.ray
        end
    end
    local report = {images = count, usable_images = usable,
        valid_image_fraction = count > 0 and usable / count or 0}
    for index = 0, last_control do
        local pair = paired[index] or {}
        local solution = pair.west and pair.east and C.triangulate(pair.west, pair.east)
        if solution and solution.ray_separation_m <= 0.10 then
            points[index] = solution.enu_m
        else
            local side = pair.west and 'east' or 'west'
            if is_control(index) and not report.next_control then
                report.next_control = published_view(survey, index, side)
            elseif not is_control(index) and not report.next_station then
                report.next_station = published_view(survey, index, side)
            end
        end
    end

    local scale, translation = 1, {0, 0, 0}
    report.control_count = (points[0] and 1 or 0) + (points[last_control] and 1 or 0)
    if points[0] and points[last_control] then
        local baseline = horizontal(points[0], points[last_control])
        if baseline > 1e-9 then
            scale = horizontal(target(0), target(last_control)) / baseline
            translation = S.sub(target(0), S.scale(points[0], scale))
        end
    end
    local inventory, corrected = {}, {}
    for index = 1, A.target_count do
        if points[index] then
            corrected[index] = S.add(S.scale(points[index], scale), translation)
            inventory[#inventory + 1] = {feature_id = feature_id(index), position_m = corrected[index]}
        end
    end
    report.feature_count = #inventory
    return frames, inventory, corrected, report
end

local function addChecks(report, corrected)
    local squared, count = 0, 0
    for index = 1, A.target_count - 1 do
        local a, b = corrected[index], corrected[index + 1]
        if a and b then
            local error_m = horizontal(a, b) - horizontal(target(index), target(index + 1))
            squared, count = squared + error_m^2, count + 1
        end
    end
    report.check_pairs = count
    if count > 0 then report.relative_rmse_m = math.sqrt(squared / count) end
end

function A.inspect(survey)
    local _, _, corrected, report = process(survey)
    addChecks(report, corrected)
    return report
end

function A.build(survey)
    local frames, inventory = process(survey)
    return {schema_version = 1, contract_id = A.contract_id, delivery_format = 'gsa_bundle_v1',
        product = 'feature_inventory', source = 'synthetic_signs', full_texture_persisted = false,
        inventory = inventory, images = B.build_images(frames, survey.redacted_through)}
end

function A.report(survey, bundle)
    local frames, inventory, corrected, report = process(survey)
    addChecks(report, corrected)
    report.format_valid, report.privacy_redacted = false, false
    if type(bundle) == 'table' and bundle.schema_version == 1 and bundle.contract_id == A.contract_id
        and bundle.delivery_format == 'gsa_bundle_v1' and bundle.product == 'feature_inventory'
        and bundle.source == 'synthetic_signs' and bundle.full_texture_persisted == false then
        local ok, actual = pcall(J.encode, bundle.inventory)
        if ok and actual == J.encode(inventory) then
            report.format_valid, report.privacy_redacted = B.review_images(frames, bundle.images)
        end
    end
    return report
end

-- Shared by private field guidance and delivery; this does not check bundle or privacy.
function A.field_failure(report)
    if report.feature_count ~= A.target_count then return 'missing_features' end
    if not finite(report.check_pairs) or report.check_pairs < 1
        or not finite(report.relative_rmse_m) or report.relative_rmse_m < 0 or report.relative_rmse_m > 0.15 + 1e-12 then
        return 'relative_rmse'
    end
    if not finite(report.valid_image_fraction) or report.valid_image_fraction < 0.85 or report.valid_image_fraction > 1 then
        return 'image_quality'
    end
end

function A.evaluate(report)
    if type(report) ~= 'table' or report.format_valid ~= true then return {reason = 'format_invalid'} end
    if report.privacy_redacted ~= true then return {reason = 'privacy_not_redacted'} end
    local reason = A.field_failure(report)
    return reason and {reason = reason} or {status = 'approved'}
end
