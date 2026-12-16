-- Standalone field/QC increment for one original University offer.
local W, J = GSA.sidewalk, GSA.codec
local id, key = 'proc_calcadas_sidewalks_loop_b_3', 'gsa.optional_sidewalk.loop_b_3.v1'

local function tell(player, line)
    outputChatBox('[GSA University] ' .. line, player, 180, 230, 255)
end

local function walking(player)
    return not isPedDead(player) and not getPedOccupiedVehicle(player) and isPedOnGround(player)
end

local function at_site(player, survey)
    return getElementDimension(player) == survey.dimension and getElementInterior(player) == survey.interior
end

local function save(account, survey)
    return setAccountData(account, key, J.encode(survey))
end

local function load(account)
    local raw = getAccountData(account, key)
    if not raw then return nil, 'Use /gsasidejob start first.' end
    local ok, survey = pcall(function() return W.restore(J.decode(raw), id) end)
    if not ok then return nil, 'Survey could not be read. /gsasidejob reset confirm clears only this exercise.' end
    return survey
end

local function status(player, survey, command)
    command = command or '/gsasidejob'
    local report = W.inspect(survey)
    local offer = assert(W.optional_offer(survey.offer_id))
    tell(player, string.format('%d/%d segments, %d/%d usable images, %d/2 controls.',
        report.feature_count, #offer.target_ids, report.usable_images, report.images, report.control_count))
    if not at_site(player, survey) then
        tell(player, 'Return to the world where you set up the survey.')
        return
    end
    local x, y = getElementPosition(player)
    local function hint(point, pass, label)
        if point then
            tell(player, string.format('%s, pass %d: east %.1f m, north %.1f m. %s capture',
                label, pass, point[1]-x, point[2]-y, command))
        end
    end
    hint(report.next_control, report.next_control_pass, 'Published control')
    if report.next_segment then
        hint(report.next_position, report.next_pass, string.format('Sidewalk segment %02d', report.next_segment))
    else
        tell(player, command == '/gsasidejob' and 'Use /gsasidejob redact, then /gsasidejob qc.'
            or 'Redact and offload the field batch, then run the protected Office review.')
    end
end

local qc_messages = {
    format_invalid = 'The synthetic bundle failed format review.',
    privacy_not_redacted = 'Run /gsasidejob redact before QC.',
    missing_features = 'Capture both passes for every assigned segment.',
    relative_rmse = 'Independent relative checks failed. Capture both published controls and retry.',
    image_quality = 'At least 80% of images must be usable. Recollect blurred views.'
}

local function ridden_bicycle(player)
    local vehicles = GSA.story_vehicles
    return not isPedDead(player) and vehicles and vehicles.riddenBy(player, 'bicycle')
end

local function capture(player, survey, persist, command, use_bicycle)
    local platform = player
    if use_bicycle then
        platform = ridden_bicycle(player)
        if not platform or not at_site(player, survey) or not at_site(platform, survey) then
            tell(player, 'Ride your owned campaign bicycle in the original survey world.'); return
        end
    elseif not walking(player) or not at_site(player, survey) then
        tell(player, 'Use the camera on foot in the world where you set up the route.'); return
    end
    local vx, vy, vz = getElementVelocity(platform)
    if type(vx) ~= 'number' or type(vy) ~= 'number' or type(vz) ~= 'number' then
        tell(player, 'Camera motion unavailable. Retry the shot.'); return
    end
    local shot, why = W.capture(survey, {getElementPosition(platform)}, {vx * 50, vy * 50, vz * 50})
    if not shot then
        local messages = {outside_station = 'Move to a station shown in status.',
            unassigned_segment = 'This segment is not assigned to this exercise.',
            capture_limit = 'Exposure limit reached. Reset the exercise to start over.'}
        tell(player, messages[why] or 'Camera position unavailable.')
        return
    end
    if not persist(survey) then tell(player, 'Capture save failed. Retry the exposure.'); return end
    if shot.pixel then tell(player, string.format('%s pass %d saved.', shot.feature_id, shot.pass))
    else tell(player, 'Image rejected. Slow down or reposition and try again.') end
    status(player, survey, command)
end

-- Shared player controls; the two workflows own separate saves and reviews.
GSA.university_field = {tell = tell, walking = walking, status = status, capture = capture,
    ridden_bicycle = ridden_bicycle}

addCommandHandler('gsasidejob', function(player, _, action, option)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    if not action then
        tell(player, 'Accessible sidewalk network / Rede de calçadas acessíveis. Starter route: segments 05, 07 and 08.')
        tell(player, 'Use /gsasidejob start, status, capture, redact or qc. This field exercise does not pay or advance the story.')
        return
    end
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then
        tell(player, 'Log in to save this University survey.')
        return
    end
    if action == 'start' then
        if getAccountData(account, key) then tell(player, 'Use /gsasidejob status to resume.'); return end
        if not walking(player) or getElementInterior(player) ~= 0 then
            tell(player, 'Stand outdoors on clear, level ground to set up the route.')
            return
        end
        local survey = W.new({getElementPosition(player)}, getElementDimension(player), getElementInterior(player), id)
        if not save(account, survey) then tell(player, 'Site save failed. Retry starting.'); return end
        tell(player, 'Use the camera on foot as the current handcart stand-in.')
        status(player, survey)
        return
    end
    if action == 'reset' then
        if option ~= 'confirm' then tell(player, 'Use /gsasidejob reset confirm to remove only this survey.'); return end
        if not getAccountData(account, key) then tell(player, 'No starter survey to reset.'); return end
        tell(player, setAccountData(account, key, false) and 'Starter survey reset.' or 'Reset failed. Survey kept.')
        return
    end
    if action ~= 'status' and action ~= 'capture' and action ~= 'redact' and action ~= 'qc' then
        tell(player, 'Use /gsasidejob for available commands.'); return
    end
    local survey, reason = load(account)
    if not survey then tell(player, reason); return end
    if action == 'status' then status(player, survey); return end
    if action == 'capture' then
        capture(player, survey, function(next_survey) return save(account, next_survey) end)
        return
    end
    if action == 'redact' then
        local count = #survey.exposures
        if count == 0 then tell(player, 'Capture images before reviewing privacy.'); return end
        if survey.redacted_through == count then tell(player, 'Current images are already reviewed.'); return end
        survey.redacted_through = count
        tell(player, save(account, survey) and 'Privacy masks applied to the current synthetic images.'
            or 'Review save failed. Retry.')
        return
    end
    local report = W.report(survey, W.build(survey))
    local decision = W.evaluate(report, id)
    if decision.status == 'approved' then
        tell(player, string.format('QC passed: %d segments, independent relative RMSE %.3f m. No payout or story credit.',
            report.feature_count, report.relative_rmse_m))
    else
        tell(player, qc_messages[decision.reason] or 'QC did not pass.')
    end
end)
