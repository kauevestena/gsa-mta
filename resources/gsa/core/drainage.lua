-- Synthetic Lost storm drains observation, reconstruction and delivery.
local S, P, C, Q = GSA.science, GSA.platform, GSA.camera, GSA.quality
local B = GSA.story_bundle
local D = {contract_id = 'contract_hist_02', capture_limit = 100, target_count = 12}
GSA.drainage = D

local spacing, north_offset = 15, 5
local rain_after = 2
local usable_numerator, usable_denominator = 4, 5
local lens = GSA.facades.lenses[GSA.facades.standard].intrinsics
local check_indices = {1, 4, 8, 12}

local function id(index) return string.format('manhole_%02d', index) end
local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function vector(value)
    return type(value) == 'table' and #value == 3 and finite(value[1]) and finite(value[2]) and finite(value[3])
end

local function target(index)
    return {(index - 1) * spacing, north_offset, 0}
end

local function station(position)
    local index = math.floor(position[1] / spacing + 0.5) + 1
    local offset = position[1] - (index - 1) * spacing
    if index >= 1 and index <= D.target_count and math.abs(offset) >= 1.5 and math.abs(offset) <= 3
        and math.abs(position[2]) <= 1.5 and math.abs(position[3]) <= 1.5 then
        return index, offset < 0 and 'west' or 'east'
    end
end

function D.new(anchor, dimension, interior, variant)
    return {schema_version = 1, anchor = anchor, dimension = dimension, interior = interior,
        variant = variant, exposure = 'standard', exposures = {}}
end

function D.restore(survey, variant)
    assert(type(survey) == 'table' and survey.schema_version == 1 and survey.variant == variant
        and vector(survey.anchor) and finite(survey.dimension) and finite(survey.interior)
        and (survey.exposure == 'standard' or survey.exposure == 'short')
        and type(survey.exposures) == 'table' and #survey.exposures <= D.capture_limit, 'Invalid drainage survey')
    local redacted = survey.redacted_through or 0
    assert(finite(redacted) and redacted % 1 == 0 and redacted >= 0 and redacted <= #survey.exposures,
        'Invalid drainage review')
    for index, shot in pairs(survey.exposures) do
        assert(type(index) == 'number' and index >= 1 and index % 1 == 0 and index <= #survey.exposures
            and type(shot) == 'table' and vector(shot.position) and vector(shot.velocity)
            and station(shot.position) and (shot.exposure == 'standard' or shot.exposure == 'short'),
            'Invalid drainage exposure')
    end
    for index = 1, #survey.exposures do assert(survey.exposures[index], 'Missing drainage exposure') end
    return survey
end

local function observe(survey, shot, sequence)
    local index, side = station(shot.position)
    local frame = {feature_id = id(index), index = index, side = side}
    local pose = P.pose(shot.position, 0, P.profiles.handheld)
    local point = target(index)
    local pixel, reason = P.project(lens, pose, point)
    if not pixel then frame.reason = reason; return frame end
    local short = shot.exposure == 'short'
    local wet = survey.variant == 'ordinary' and sequence > rain_after
    local blur = Q.blur(lens, pose, point, shot.velocity) * (short and 0.5 or 1)
    -- Deterministic rain proxy in pixel units. It does not alter the inventory thresholds.
    if wet then blur = blur + (short and 0.5 or 1.8) end
    if blur > Q.max_blur_px then
        frame.reason = wet and 'rain_blur' or 'motion_blur'
        return frame
    end
    frame.pixel = pixel
    local corners = {}
    for _, offset in ipairs({{-0.3,-0.3,0},{0.3,-0.3,0},{0.3,0.3,0},{-0.3,0.3,0}}) do
        local corner = P.project(lens, pose, S.add(point, offset))
        if corner then corners[#corners + 1] = corner end
    end
    frame.cell_pixels = corners
    -- The teaching GNSS bias is independent of the target and is never removed using check coordinates.
    local estimated = P.pose(S.add(shot.position, {0.36, -0.24, 0.08}), 0, P.profiles.handheld)
    frame.ray = P.ray(lens, estimated, pixel)
    return frame
end

function D.capture(survey, xyz, velocity)
    if not vector(xyz) or not vector(velocity) then return nil, 'frame_unavailable' end
    local position = S.sub(xyz, survey.anchor)
    if not station(position) then return nil, 'outside_station' end
    if #survey.exposures >= D.capture_limit then return nil, 'capture_limit' end
    local shot = {position = position, velocity = velocity, exposure = survey.exposure}
    local sequence = #survey.exposures + 1
    survey.exposures[sequence] = shot
    return observe(survey, shot, sequence)
end

local function process(survey)
    local frames, paired, inventory = {}, {}, {}
    local usable, next_position, next_side = 0
    for index, shot in ipairs(survey.exposures) do
        local frame = observe(survey, shot, index)
        frames[index] = frame
        if frame.ray then
            usable = usable + 1
            paired[frame.index] = paired[frame.index] or {}
            paired[frame.index][frame.side] = frame.ray
        end
    end
    for index = 1, D.target_count do
        local pair = paired[index] or {}
        local solution = pair.west and pair.east and C.triangulate(pair.west, pair.east)
        if solution and solution.ray_separation_m <= 0.10 then
            inventory[#inventory + 1] = {feature_id = id(index), position_m = solution.enu_m}
        elseif not next_position then
            next_side = pair.west and 'east' or 'west'
            local offset = next_side == 'west' and -2 or 2
            next_position = S.add(survey.anchor, {(index - 1) * spacing + offset, 0, 0})
        end
    end
    local count = #frames
    return frames, inventory, {
        feature_count = #inventory, images = count, usable_images = usable,
        valid_image_fraction = count > 0 and usable / count or 0,
        next_position = next_position, next_side = next_side,
        raining = survey.variant == 'ordinary' and count >= rain_after
    }
end

local function add_checks(report, inventory)
    local points, count, squared_error = {}, 0, 0
    for _, record in ipairs(inventory) do points[record.feature_id] = record.position_m end
    for _, index in ipairs(check_indices) do
        local point = points[id(index)]
        if point then
            local diff = S.sub(point, target(index))
            squared_error = squared_error + diff[1]^2 + diff[2]^2 + diff[3]^2
            count = count + 1
        end
    end
    report.checkpoint_count = count
    if count >= 3 then report.absolute_rmse_m = math.sqrt(squared_error / count) end
end

function D.inspect(survey)
    local _, inventory, report = process(survey)
    add_checks(report, inventory)
    return report
end

function D.build(survey)
    local frames, inventory = process(survey)
    return {schema_version = 1, delivery_format = 'gsa_bundle_v1', contract_id = D.contract_id,
        product = 'feature_inventory', source = 'synthetic_drains', full_texture_persisted = false,
        inventory = inventory, images = B.build_images(frames, survey.redacted_through)}
end

local function same_inventory(submitted, expected)
    if type(submitted) ~= 'table' or #submitted ~= #expected then return false end
    for index, record in ipairs(expected) do
        local entry = submitted[index]
        if type(entry) ~= 'table' or entry.feature_id ~= record.feature_id or not vector(entry.position_m) then
            return false
        end
        for axis = 1, 3 do
            if entry.position_m[axis] ~= record.position_m[axis] then return false end
        end
    end
    return true
end

function D.report(survey, bundle)
    local frames, inventory, report = process(survey)
    add_checks(report, inventory)
    report.format_valid, report.privacy_redacted = false, false
    if type(bundle) == 'table' and bundle.schema_version == 1 and bundle.delivery_format == 'gsa_bundle_v1'
        and bundle.contract_id == D.contract_id and bundle.product == 'feature_inventory'
        and bundle.source == 'synthetic_drains' and bundle.full_texture_persisted == false
        and same_inventory(bundle.inventory, inventory) then
        report.format_valid, report.privacy_redacted = B.review_images(frames, bundle.images)
    end
    return report
end

function D.usable_views_needed(report)
    -- Solve (usable + n)/(images + n) >= 4/5 without rounding at the 80% boundary.
    local shortfall = usable_numerator * report.images - usable_denominator * report.usable_images
    return math.max(0, math.ceil(shortfall / (usable_denominator - usable_numerator)))
end

function D.evaluate(report)
    if type(report) ~= 'table' or report.format_valid ~= true then return {reason = 'format_invalid'} end
    if report.privacy_redacted ~= true then return {reason = 'privacy_not_redacted'} end
    if not finite(report.feature_count) or report.feature_count < math.ceil(D.target_count * 0.90)
        or report.feature_count > D.target_count or report.feature_count % 1 ~= 0 then
        return {reason = 'missing_features'}
    end
    if not finite(report.checkpoint_count) or report.checkpoint_count < 3 or not finite(report.absolute_rmse_m)
        or report.absolute_rmse_m < 0 or report.absolute_rmse_m > 2 then
        return {reason = 'absolute_rmse'}
    end
    if not finite(report.valid_image_fraction) or report.valid_image_fraction < usable_numerator / usable_denominator or report.valid_image_fraction > 1 then
        return {reason = 'image_quality'}
    end
    return {status = 'approved'}
end
