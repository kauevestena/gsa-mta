-- Synthetic HIST-03 route. Camera projections, control adjustment and check evaluation use separate data.
local S, P, Q, J = GSA.science, GSA.platform, GSA.quality, GSA.codec
local B = GSA.story_bundle
local W = {contract_id = 'contract_hist_03', target_count = 8, capture_limit = 100, spacing = 25}
GSA.sidewalk = W

local lens = GSA.facades.lenses[GSA.facades.standard].intrinsics
local mount = {lever = {0, 0, 1.1}, yaw = 0}
local passes = {
    {y = 0, bias = {0, 0.30, 0.06}, control = {0, 4, 0.08}},
    {y = 2, bias = {0, 0.78, 0.16}, control = {0, 6.4, 0.22}}
}

local function finite(n)
    return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

local function vector(v)
    return type(v) == 'table' and #v == 3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

local function station(position)
    local index = math.floor(position[1] / W.spacing + 0.5)
    local offset = position[1] - index * W.spacing
    if index < 0 or index > W.target_count or math.abs(offset + 2) > 0.5 or math.abs(position[3]) > 1 then
        return nil
    end
    for pass, profile in ipairs(passes) do
        if math.abs(position[2] - profile.y) <= 0.5 then return index, pass end
    end
end

function W.new(anchor, dimension, interior)
    return {schema_version = 1, anchor = anchor, dimension = dimension, interior = interior, exposures = {}}
end

function W.restore(survey)
    assert(type(survey) == 'table' and survey.schema_version == 1 and vector(survey.anchor)
        and finite(survey.dimension) and finite(survey.interior) and type(survey.exposures) == 'table'
        and #survey.exposures <= W.capture_limit, 'Invalid sidewalk survey')
    local reviewed = survey.redacted_through or 0
    assert(finite(reviewed) and reviewed % 1 == 0 and reviewed >= 0 and reviewed <= #survey.exposures,
        'Invalid sidewalk review')
    local count = 0
    for index, shot in pairs(survey.exposures) do
        assert(type(index) == 'number' and index >= 1 and index % 1 == 0 and index <= #survey.exposures
            and type(shot) == 'table' and vector(shot.position) and vector(shot.velocity)
            and station(shot.position), 'Invalid sidewalk exposure')
        count = count + 1
    end
    assert(count == #survey.exposures, 'Missing sidewalk exposure')
    return survey
end

local function inventory_target(index, pass)
    local width = 1.8 + 0.1 * index
    local curb = 0.10 + 0.01 * index
    return {index * W.spacing, pass == 1 and 4 or 4 + width, pass == 1 and 0 or curb}
end

-- These separate marks appear in the synthetic camera frames. Their coordinates
-- never enter the pass translation fit or inventory reconstruction.
local function checkpoint(index, pass)
    return {index * W.spacing, pass == 1 and 4.35 or 6.15, pass == 1 and 0.04 or 0.20}
end

local function intersect(lens_pose, pixel, plane_x)
    local ray = P.ray(lens, lens_pose, pixel)
    if not ray or math.abs(ray.direction[1]) < 1e-9 then return nil end
    local range = (plane_x - ray.origin[1]) / ray.direction[1]
    if range <= 0 then return nil end
    return S.add(ray.origin, S.scale(ray.direction, range))
end

local function observe(shot)
    local index, pass = station(shot.position)
    local profile = passes[pass]
    local control = index == 0
    local point = control and profile.control or inventory_target(index, pass)
    local pose = P.pose(shot.position, 0, mount)
    local frame = {index = index, pass = pass, feature_id = control and ('control_' .. pass)
        or string.format('sidewalk_seg_%02d', index)}
    local pixel, reason = P.project(lens, pose, point)
    if not pixel then frame.reason = reason; return frame end
    if Q.blur(lens, pose, point, shot.velocity) > Q.max_blur_px then
        frame.reason = 'motion_blur'
        return frame
    end
    local estimate = P.pose(S.add(shot.position, profile.bias), 0, mount)
    frame.point = intersect(estimate, pixel, index * W.spacing)
    if not frame.point then frame.reason = 'missing_intersection'; return frame end
    frame.pixel = pixel
    if not control then
        local check_pixel = P.project(lens, pose, checkpoint(index, pass))
        if check_pixel then
            frame.check = intersect(estimate, check_pixel, index * W.spacing)
            frame.cell_pixels = {check_pixel}
        end
    end
    return frame
end

function W.capture(survey, xyz, velocity)
    if not vector(xyz) or not vector(velocity) then return nil, 'frame_unavailable' end
    local position = S.sub(xyz, survey.anchor)
    if not station(position) then return nil, 'outside_station' end
    if #survey.exposures >= W.capture_limit then return nil, 'capture_limit' end
    local shot = {position = position, velocity = velocity}
    survey.exposures[#survey.exposures + 1] = shot
    return observe(shot)
end

local function measure(a, b)
    local d = S.sub(b, a)
    return math.sqrt(d[1]^2 + d[2]^2), d[3]
end

local function published_station(survey, index, pass)
    return S.add(survey.anchor, {index * W.spacing - 2, passes[pass].y, 0})
end

local function missing_pass(pair)
    return pair[1] and 2 or 1
end

local function process(survey)
    local frames, observations, corrections = {}, {}, {}
    local usable, count = 0, 0
    for sequence, shot in ipairs(survey.exposures) do
        local frame = observe(shot)
        frames[sequence] = frame
        if frame.index > 0 then
            count = count + 1
            if frame.pixel then
                usable = usable + 1
                observations[frame.index] = observations[frame.index] or {}
                observations[frame.index][frame.pass] = frame
            end
        elseif frame.pixel then
            corrections[frame.pass] = S.sub(passes[frame.pass].control, frame.point)
        end
    end

    local inventory, checks = {}, {}
    local report = {valid_image_fraction = count > 0 and usable / count or 0,
        images = count, usable_images = usable, control_count = (corrections[1] and 1 or 0) + (corrections[2] and 1 or 0)}
    local near, far = corrections[1] or {0, 0, 0}, corrections[2] or {0, 0, 0}
    for index = 1, W.target_count do
        local pair = observations[index] or {}
        if pair[1] and pair[2] then
            local width, height = measure(S.add(pair[1].point, near), S.add(pair[2].point, far))
            inventory[#inventory + 1] = {feature_id = pair[1].feature_id, width_m = width, curb_height_m = height}
            if pair[1].check and pair[2].check then
                checks[#checks + 1] = {index = index, near = S.add(pair[1].check, near), far = S.add(pair[2].check, far)}
            end
        elseif not report.next_position then
            report.next_segment = index
            report.next_pass = missing_pass(pair)
            report.next_position = published_station(survey, index, report.next_pass)
        end
    end
    if report.control_count < 2 then
        report.next_control_pass = corrections[1] and 2 or 1
        report.next_control = published_station(survey, 0, report.next_control_pass)
    end
    report.feature_count = #inventory
    return frames, inventory, checks, report, observations
end

local function addChecks(report, checks)
    local sum = 0
    for _, pair in ipairs(checks) do
        local width, height = measure(pair.near, pair.far)
        local ref_width, ref_height = measure(checkpoint(pair.index, 1), checkpoint(pair.index, 2))
        sum = sum + (width - ref_width)^2 + (height - ref_height)^2
    end
    report.check_pairs = #checks
    if #checks > 0 then report.relative_rmse_m = math.sqrt(sum / (2 * #checks)) end
end

function W.inspect(survey)
    local _, _, checks, report = process(survey)
    addChecks(report, checks)
    return report
end

function W.measurement(survey, segment)
    if not finite(segment) or segment % 1 ~= 0 or segment < 1 or segment > W.target_count then return nil end
    local _, inventory, _, report, observations = process(survey)
    local id = string.format('sidewalk_seg_%02d', segment)
    for _, feature in ipairs(inventory) do
        if feature.feature_id == id then return feature, report.control_count end
    end
    -- Only the public acquisition station is returned, never a checkpoint or measurement.
    local pass = missing_pass(observations[segment] or {})
    return nil, report.control_count, published_station(survey, segment, pass), pass
end

function W.build(survey)
    local frames, inventory = process(survey)
    return {schema_version = 1, contract_id = W.contract_id, delivery_format = 'gsa_bundle_v1',
        product = 'feature_inventory', source = 'synthetic_sidewalks', full_texture_persisted = false,
        inventory = inventory, images = B.build_images(frames, survey.redacted_through)}
end

function W.report(survey, bundle)
    local frames, inventory, checks, report = process(survey)
    addChecks(report, checks)
    report.format_valid, report.privacy_redacted = false, false
    if type(bundle) == 'table' and bundle.schema_version == 1 and bundle.contract_id == W.contract_id
        and bundle.delivery_format == 'gsa_bundle_v1' and bundle.product == 'feature_inventory'
        and bundle.source == 'synthetic_sidewalks' and bundle.full_texture_persisted == false then
        local ok, actual = pcall(J.encode, bundle.inventory)
        if ok and actual == J.encode(inventory) then
            report.format_valid, report.privacy_redacted = B.review_images(frames, bundle.images)
        end
    end
    return report
end

function W.evaluate(report)
    if type(report) ~= 'table' or report.format_valid ~= true then return {reason = 'format_invalid'} end
    if report.privacy_redacted ~= true then return {reason = 'privacy_not_redacted'} end
    if report.feature_count ~= W.target_count then return {reason = 'missing_features'} end
    if not finite(report.check_pairs) or report.check_pairs < 1
        or not finite(report.relative_rmse_m) or report.relative_rmse_m < 0 or report.relative_rmse_m > 0.20 + 1e-12 then
        return {reason = 'relative_rmse'}
    end
    if not finite(report.valid_image_fraction) or report.valid_image_fraction < 0.80 or report.valid_image_fraction > 1 then
        return {reason = 'image_quality'}
    end
    return {status = 'approved'}
end
