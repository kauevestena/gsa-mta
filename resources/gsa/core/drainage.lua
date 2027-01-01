-- Synthetic Lost storm drains observation, reconstruction and delivery.
local S, P, C, Q = GSA.science, GSA.platform, GSA.camera, GSA.quality
local B = GSA.story_bundle
local D = {contract_id = 'contract_hist_02', capture_limit = 100, target_count = 12, captured_weather_model = "calendar-v1"}
GSA.drainage = D

local spacing, north_offset = 15, 5
local rain_after = 2
local usable_numerator, usable_denominator = 4, 5
local lens = GSA.facades.lenses[GSA.facades.standard].intrinsics
local check_indices = {1, 4, 8, 12}
local story_indices = {1,2,3,4,5,6,7,8,9,10,11,12}

local function id(index) return string.format('manhole_%02d', index) end

-- Small, source-pinned optional scopes. They do not inherit HIST-02 rain,
-- 11-of-12 completion, or the historical campaign's settlement.
local function optional(variant, storage, indices)
    local selected, ids = {}, {}
    for i, index in ipairs(indices) do
        selected[index], ids[i] = true, id(index)
    end
    return {variant=variant, storage_units=storage, indices=indices, selected=selected, ids=ids}
end

local optional_routes = {
    proc_drenagem_drainage_east_7 = optional('drainage_east', 16, {7,9,11,12}),
    proc_drenagem_drainage_west_8 = optional('drainage_west', 14, {1,3,4,5}),
    proc_drenagem_drainage_east_21 = optional('drainage_east', 16, {7,8,9,10,11,12}),
    proc_drenagem_drainage_west_22 = optional('drainage_west', 14, {1,2,3,4,5,6}),
}

local function offer_scope(offer_id)
    if offer_id == nil then return nil end
    return assert(optional_routes[offer_id], 'Unknown optional drainage offer')
end

function D.optional_offer(offer_id)
    local scope = optional_routes[offer_id]
    if not scope then return nil end
    local target_ids = {}
    for i, name in ipairs(scope.ids) do target_ids[i] = name end
    return {id=offer_id, variant=scope.variant, target_ids=target_ids, storage_units=scope.storage_units,
        minimum_platform_level=0, base_coords=220+25*#target_ids, base_xp=75+5*#target_ids,
        city_hall_reputation=1}
end

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

-- Original HIST-02 onset predicate. Accept explicit calendar snapshots;
-- the current teaching route still uses its separate exposure proxy.
function D.starts_original_rain(sample)
    if type(sample) ~= 'table' or sample.mission ~= 'HIST-02'
        or sample.active ~= true or sample.already_raining ~= false then return false end
    local accepted, now, expiry = sample.accepted_game_seconds, sample.current_game_seconds, sample.expiry_game_seconds
    if not finite(accepted) or not finite(now) or not finite(expiry)
        or accepted < 0 or now < accepted or expiry < accepted then return false end
    return now >= accepted + 3 * 3600 and now <= expiry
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

local function valid_weather_model(variant, offer_id, model)
    return model == nil or (model == D.captured_weather_model and variant == 'ordinary' and offer_id == nil)
end

local function valid_capture_weather(model, wet)
    return (model == nil and wet == nil) or (model == D.captured_weather_model and type(wet) == 'boolean')
end

-- Published camera station centers only. No target/check truth or scene validation.
function D.public_site_span()
    return {count=D.target_count*2,east_min=-2,east_max=(D.target_count-1)*spacing+2,north_min=0,north_max=0}
end

function D.new(anchor, dimension, interior, variant, offer_id, weather_model)
    local scope = offer_scope(offer_id)
    assert(not scope or variant == scope.variant,
        'Drainage variant does not match its offer')
    assert(valid_weather_model(variant, offer_id, weather_model), 'Invalid drainage weather model')
    return {schema_version = 1, anchor = anchor, dimension = dimension, interior = interior,
        variant = variant, offer_id = offer_id, weather_model = weather_model, exposure = 'standard', exposures = {}}
end

function D.restore(survey, variant, offer_id)
    local scope = offer_scope(offer_id)
    assert(not scope or variant == scope.variant, 'Drainage variant does not match its offer')
    assert(type(survey) == 'table' and survey.schema_version == 1 and survey.variant == variant
        and survey.offer_id == offer_id and vector(survey.anchor) and finite(survey.dimension) and finite(survey.interior)
        and (survey.exposure == 'standard' or survey.exposure == 'short')
        and type(survey.exposures) == 'table' and #survey.exposures <= D.capture_limit, 'Invalid drainage survey')
    assert(valid_weather_model(variant, offer_id, survey.weather_model), 'Invalid drainage weather model')
    local redacted = survey.redacted_through or 0
    assert(finite(redacted) and redacted % 1 == 0 and redacted >= 0 and redacted <= #survey.exposures,
        'Invalid drainage review')
    for index, shot in pairs(survey.exposures) do
        assert(type(index) == 'number' and index >= 1 and index % 1 == 0 and index <= #survey.exposures
            and type(shot) == 'table' and vector(shot.position) and vector(shot.velocity)
            and (shot.exposure == 'standard' or shot.exposure == 'short')
            and valid_capture_weather(survey.weather_model, shot.wet_at_capture), 'Invalid drainage exposure')
        local target_index = station(shot.position)
        assert(target_index and (not scope or scope.selected[target_index]), 'Exposure outside drainage assignment')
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
    local wet
    if survey.weather_model == D.captured_weather_model then
        wet = shot.wet_at_capture
    else
        wet = survey.variant == 'ordinary' and sequence > rain_after
    end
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

function D.capture(survey, xyz, velocity, wet_at_capture)
    -- Explicit weather comes from a trusted acquisition adapter, never a
    -- player-supplied command or a clock at review time.
    if not valid_capture_weather(survey.weather_model, wet_at_capture) then
        return nil, 'weather_unavailable'
    end
    if not vector(xyz) or not vector(velocity) then return nil, 'frame_unavailable' end
    local position = S.sub(xyz, survey.anchor)
    local index = station(position)
    if not index then return nil, 'outside_station' end
    local scope = offer_scope(survey.offer_id)
    if scope and not scope.selected[index] then return nil, 'unassigned_target' end
    if #survey.exposures >= D.capture_limit then return nil, 'capture_limit' end
    local shot = {position = position, velocity = velocity, exposure = survey.exposure,
        wet_at_capture = wet_at_capture}
    local sequence = #survey.exposures + 1
    survey.exposures[sequence] = shot
    return observe(survey, shot, sequence)
end

local function process(survey)
    local frames, paired, inventory = {}, {}, {}
    local usable, next_position, next_side, next_feature_id = 0
    for index, shot in ipairs(survey.exposures) do
        local frame = observe(survey, shot, index)
        frames[index] = frame
        if frame.ray then
            usable = usable + 1
            paired[frame.index] = paired[frame.index] or {}
            paired[frame.index][frame.side] = frame.ray
        end
    end
    local scope = offer_scope(survey.offer_id)
    local selection = scope and scope.indices or story_indices
    for _, index in ipairs(selection) do
        local pair = paired[index] or {}
        local solution = pair.west and pair.east and C.triangulate(pair.west, pair.east)
        if solution and solution.ray_separation_m <= 0.10 then
            inventory[#inventory + 1] = {feature_id = id(index), position_m = solution.enu_m}
        elseif not next_position then
            next_side = pair.west and 'east' or 'west'
            next_feature_id = id(index)
            local offset = next_side == 'west' and -2 or 2
            next_position = S.add(survey.anchor, {(index - 1) * spacing + offset, 0, 0})
        end
    end
    local count = #frames
    local raining = survey.variant == 'ordinary' and count >= rain_after
    if survey.weather_model == D.captured_weather_model then
        raining = count > 0 and survey.exposures[count].wet_at_capture == true
    end
    return frames, inventory, {
        feature_count = #inventory, images = count, usable_images = usable,
        valid_image_fraction = count > 0 and usable / count or 0,
        next_position = next_position, next_side = next_side, next_feature_id = next_feature_id,
        raining = raining
    }
end

local function add_checks(report, inventory, scope)
    local points, count, squared_error = {}, 0, 0
    local targets = scope and scope.indices or check_indices
    for _, record in ipairs(inventory) do points[record.feature_id] = record.position_m end
    for _, index in ipairs(targets) do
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
    add_checks(report, inventory, offer_scope(survey.offer_id))
    return report
end

function D.build(survey)
    local frames, inventory = process(survey)
    return {schema_version = 1, delivery_format = 'gsa_bundle_v1', contract_id = survey.offer_id or D.contract_id,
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

function D.report(survey, bundle, with_office_frames)
    local frames, inventory, report = process(survey)
    add_checks(report, inventory, offer_scope(survey.offer_id))
    if survey.offer_id then
        report.feature_ids = {}
        for i, record in ipairs(inventory) do report.feature_ids[i] = record.feature_id end
    end
    report.format_valid, report.privacy_redacted = false, false
    if type(bundle) == 'table' and bundle.schema_version == 1 and bundle.delivery_format == 'gsa_bundle_v1'
        and bundle.contract_id == (survey.offer_id or D.contract_id) and bundle.product == 'feature_inventory'
        and bundle.source == 'synthetic_drains' and bundle.full_texture_persisted == false
        and same_inventory(bundle.inventory, inventory) then
        report.format_valid, report.privacy_redacted = B.review_images(frames, bundle.images)
    end
    -- Dialogue can read the already replayed rejection reasons. The report and bundle stay unchanged.
    if with_office_frames then return report, frames end
    return report
end

function D.usable_views_needed(report)
    -- Solve (usable + n)/(images + n) >= 4/5 without rounding at the 80% boundary.
    local shortfall = usable_numerator * report.images - usable_denominator * report.usable_images
    return math.max(0, math.ceil(shortfall / (usable_denominator - usable_numerator)))
end

function D.evaluate_optional(report, offer_id)
    local scope = assert(offer_scope(offer_id), 'Optional drainage offer required')
    if type(report) ~= 'table' or report.format_valid ~= true then return {reason = 'format_invalid'} end
    if report.privacy_redacted ~= true then return {reason = 'privacy_not_redacted'} end
    if report.feature_count ~= #scope.ids or type(report.feature_ids) ~= 'table'
        or #report.feature_ids ~= #scope.ids then return {reason = 'missing_features'} end
    for i, expected in ipairs(scope.ids) do
        if report.feature_ids[i] ~= expected then return {reason = 'missing_features'} end
    end
    -- Compare reconstructed points with the independent simulated reference
    -- in add_checks; those truth coordinates are never fed into the fit.
    if not finite(report.checkpoint_count) or report.checkpoint_count < 3 or not finite(report.absolute_rmse_m)
        or report.absolute_rmse_m < 0 or report.absolute_rmse_m > 2 then
        return {reason = 'absolute_rmse'}
    end
    if not finite(report.valid_image_fraction) or report.valid_image_fraction < usable_numerator / usable_denominator
        or report.valid_image_fraction > 1 then return {reason = 'image_quality'} end
    return {status = 'approved'}
end

-- Original playable City Hall settlement for the pinned short and full routes. The caller supplies elapsed game seconds, not a wall-clock delta.
-- This computes a quote; it cannot claim credit or change campaign state.
function D.optional_quote(report, offer_id, elapsed_game_seconds)
    local offer = D.optional_offer(offer_id)
    if not offer or not finite(elapsed_game_seconds) or elapsed_game_seconds < 0 then
        return nil, 'invalid_quote'
    end
    if D.evaluate_optional(report, offer_id).status ~= 'approved' then
        return nil, 'review_required'
    end
    if elapsed_game_seconds > 43200 then return nil, 'expired' end
    local function clamp(x) return math.max(0, math.min(1, x)) end
    local image = clamp((report.valid_image_fraction-0.80)/(0.98-0.80))
    local absolute = clamp((2-report.absolute_rmse_m)/(2-0.5))
    local quality = (image+absolute)*0.5
    local factor = 0.8+0.2*quality
    local late_hours = math.max(0, (elapsed_game_seconds-28800)/3600)
    local penalty = math.min(0.50, late_hours*0.05)
    local stars = quality>=1-1e-9 and 5 or quality>=0.75-1e-9 and 4
        or quality>=0.50-1e-9 and 3 or quality>=0.25-1e-9 and 2 or 1
    return {coords=math.floor(offer.base_coords*factor*(1-penalty)), xp=math.floor(offer.base_xp*factor),
        city_hall_reputation=stars==5 and 3 or offer.city_hall_reputation, stars=stars}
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

-- The original HIST-02 calculator, only for prepared passing/compliant
-- examples. This does not assess a product, settle a port job or write a ledger.
function D.original_quote_reference(accepted, delivered, quality, request)
    if not finite(accepted) or accepted<0 or not finite(delivered) or delivered<accepted
        or not finite(quality) or quality<0 or quality>1
        or (request~='auto' and request~='full' and request~='partial') then return nil end
    if delivered>accepted+27000 then
        return {eligible=false,expired=true,reason='quote.rejected.expired',
            coords=0,xp=0,reputation=-1,stars=0}
    end
    if request=='partial' then
        return {eligible=false,expired=false,reason='quote.rejected.cq_failed',
            coords=0,xp=0,reputation=0,stars=0}
    end
    local late=math.max(0,(delivered-accepted-21600)/3600)
    local penalty=math.min(.5,late*.05)
    local factor=.8+.2*quality
    local stars=quality>=1-1e-9 and 5 or quality>=.75-1e-9 and 4
        or quality>=.5-1e-9 and 3 or quality>=.25-1e-9 and 2 or 1
    return {eligible=true,expired=false,coords=math.floor(400*factor*(1-penalty)),
        xp=math.floor(100*factor),reputation=stars==5 and 3 or 2,stars=stars}
end

function D.original_quote_examples()
    local accepted=79200 -- 22:00, monotonic game seconds
    local examples={
        {id='exact_due_at_excellent_quality',time=100800,quality=1,request='auto'},
        {id='one_second_late_rounds_down',time=100801,quality=1,request='auto'},
        {id='one_hour_late',time=104400,quality=1,request='auto'},
        {id='exact_expiry_is_eligible',time=106200,quality=1,request='auto'},
        {id='after_expiry_is_ineligible',time=106201,quality=1,request='auto'},
        {id='late_penalty_scales_coords_not_xp',time=104400,quality=.5,request='auto'},
        {id='partial_cannot_be_requested',time=100800,quality=1,request='partial'},
    }
    for _, example in ipairs(examples) do
        example.result=D.original_quote_reference(accepted,example.time,example.quality,example.request)
    end
    return examples
end

-- Original smoke recipe is a reference, not the port's handheld geometry.
function D.original_two_pass_reference()
    return {platform='handcart', west={-1.5,-5,0}, east={1.5,-5,0},
        platform_height_m=100, first_review='needs_parallax',
        second_review='approved_after_both_passes', original_check_samples=12}
end

-- A disposable teaching survey. Snapshots are frozen in memory only, never
-- read from or written to the player's account or the live weather clock.
function D.two_pass_practice(anchor)
    local J=GSA.codec
    anchor=anchor or {0,0,0}
    local survey=D.new(anchor,0,0,'ordinary',nil,D.captured_weather_model)
    local function pass(side,wet)
        for i=1,D.target_count do
            local position=S.add(anchor,{(i-1)*spacing+side*2,0,0})
            local view=D.capture(survey,position,{0,0,0},wet)
            assert(view and view.ray and view.feature_id==id(i))
        end
    end
    local function snapshot()
        survey.redacted_through=#survey.exposures
        return J.encode(survey),J.encode(D.build(survey))
    end
    local function review(state,bundle)
        local frozen=D.restore(J.decode(state),'ordinary')
        local report=D.report(frozen,J.decode(bundle))
        report.result=D.evaluate(report)
        return report
    end
    pass(-1,false)
    local first_state,first_bundle=snapshot()
    local first=review(first_state,first_bundle)
    -- The second pass occurs after an announced rain boundary in this
    -- exercise only. The live weather adapter remains responsible for time.
    survey=D.restore(J.decode(first_state),'ordinary')
    survey.exposure='short'
    pass(1,true)
    local second_state,second_bundle=snapshot()
    return {first=first,second=review(second_state,second_bundle),
        earlier=review(first_state,first_bundle)}
end
