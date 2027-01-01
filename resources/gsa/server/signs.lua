local Story, A, Vehicles, J = GSA.story, GSA.signs, GSA.story_vehicles, GSA.codec
local key = 'gsa.story.hist04.survey.v1'
local Custody=GSA.signs_story_custody
local function digest(bytes) return hash('sha256',bytes):lower() end
local site_missing = 'Set the route with /gsasignssite in a clear, level area.'

local function tell(player, message)
    outputChatBox('[GSA Signs] ' .. message, player, 180, 230, 255)
end

local messages = {
    login_required = 'Log in to use the avenue survey.',
    invalid_save = 'Campaign save could not be loaded.',
    mission_locked = 'Deliver HIST-03 to unlock Avenue Traffic Signs.',
    available = 'Accept Avenue Traffic Signs with /gsastorystart hist-04.',
    completed = 'Avenue Traffic Signs has already been delivered.',
    format_invalid = 'Collect usable inventory images before delivery.',
    privacy_not_redacted = 'Review the current images with /gsasignsredact.',
    missing_features = 'Capture two usable views of all twelve signs.',
    relative_rmse = 'Sign spacing failed the 0.15 m relative check. Observe both published controls and retry.',
    image_quality = 'At least 85% of images must be usable. Recollect with an oblique view and lower speed.',
    outside_station = 'Move to a sign or control station shown by /gsastory hist-04.',
    frame_unavailable = 'Camera position or motion unavailable.',
    capture_limit = 'Exposure limit reached. /gsasignsreset confirm clears the capture log.',
    motion_blur = 'Motion blurred this image. Slow down and recollect.'
}

local function activeAccount(player)
    local campaign, account, reason = Story.load(player, 'HIST-04')
    if campaign and campaign.state == 'active' then return account end
    if reason ~= 'player_required' then tell(player, messages[reason or campaign.state]) end
end

local function readSurvey(account)
    local raw = getAccountData(account, key)
    if not raw then return nil, site_missing end
    local ok, survey = pcall(function() return A.restore(J.decode(raw)) end)
    if not ok then return nil, 'Survey save could not be loaded. /gsasignssite relocate starts over.' end
    return survey, nil, raw
end

local function activeSurvey(player)
    local account = activeAccount(player)
    if not account then return end
    local survey, reason, raw = readSurvey(account)
    if not survey then tell(player, reason); return end
    return survey, account, raw
end

local function sameWorld(element, survey)
    return getElementDimension(element) == survey.dimension and getElementInterior(element) == survey.interior
end

local function uploadPosition(player,survey)
    local scooter=Vehicles.riddenBy(player,'scooter')
    if isPedDead(player) or not sameWorld(player,survey) or (scooter and not sameWorld(scooter,survey)) then return nil end
    return getElementPosition(scooter or player)
end
local function showUploadPoint(player,survey)
    local x,y,z=uploadPosition(player,survey)
    if not x then tell(player,'Return to the dimension and interior where you set the route.');return end
    tell(player,string.format('Upload point (site anchor): east %.1f m, north %.1f m, up %.1f m. /gsasignsoffload',
        survey.anchor[1]-x,survey.anchor[2]-y,survey.anchor[3]-z))
end

function Story.showSigns(player, _, account)
    local survey, reason = readSurvey(account)
    if not survey then
        if reason == site_missing then
            tell(player, 'Dona Clara: The original route uses an RGB camera, basic GNSS and published controls.')
        end
        tell(player, reason)
        return
    end
    local report = A.inspect(survey)
    tell(player, string.format('%d/%d signs, %d/%d usable images, %d/2 published controls.',
        report.feature_count, A.target_count, report.usable_images, report.images, report.control_count))
    if report.relative_rmse_m then
        tell(player, string.format('Relative spacing RMSE %.3f m (%d pairs, limit 0.15 m).',
            report.relative_rmse_m, report.check_pairs))
    end
    if not sameWorld(player, survey) then
        tell(player, 'Return to the dimension and interior where you set the route.')
        return
    end
    local x, y = getElementPosition(Vehicles.riddenBy(player, 'scooter') or player)
    local function guide(station)
        if station then
            tell(player, string.format('%s %s view. East offset %.1f m, north offset %.1f m. /gsasignscapture',
                station.feature_id, station.side, station.position[1] - x, station.position[2] - y))
        end
    end
    local protected=Custody.review(survey,survey.protection,digest)
    if protected then
        tell(player,string.format('Photos on device: %d. Protected: %d. Protected controls: %d/2.',
            protected.pending_count,protected.protected_count,protected.report.control_count))
    else
        tell(player,string.format('Photos on device: %d. No verified protected copy.',#survey.exposures))
    end
    guide(report.next_control)
    guide(report.next_station)
    if report.feature_count == A.target_count then
        local failure = A.field_failure(report)
        if failure == 'relative_rmse' then
            if not report.relative_rmse_m then
                tell(player, 'No valid spacing check yet. Verify both published controls and recollect sign pairs before delivery.')
            elseif report.next_control then
                tell(player, 'Spacing check exceeds 0.15 m. Capture the missing published control view shown above before delivery.')
            else
                tell(player, 'Spacing check exceeds 0.15 m. Recheck the control and sign pairs before delivery.')
            end
        elseif failure == 'image_quality' then
            if #survey.exposures >= A.capture_limit then
                tell(player, 'Below 85% usable with no capture slots left. /gsasignsreset confirm clears exposures but keeps the site.')
            else
                tell(player, 'Below 85% usable. Retake signs from the published same-side oblique views before review.')
            end
        elseif not failure then
            tell(player, 'First offload at the site anchor with /gsasignsoffload. Field counts do not approve Office delivery.')
            tell(player, 'Inspector Bia: Use /gsasignsredact to review images and /gsasignsdeliver to submit for validation.')
        end
    end
end

addCommandHandler('gsasignssite', function(player, _, intent, locale, extra)
    local account = activeAccount(player)
    if not account then return end
    if not Story.siteIntent(player,'gsasignssite','HIST-04',intent,locale,extra,account,key,function() return readSurvey(account) end) then return end
    local expected=getAccountData(account,key)
    if expected and intent ~= 'relocate' then
        tell(player, 'Site already set. /gsasignssite relocate moves it here and discards exposures.')
        return
    end
    if getElementInterior(player) ~= 0 or isPedDead(player) or getPedOccupiedVehicle(player) or not isPedOnGround(player) then
        tell(player, 'Stand on foot outdoors on clear, level ground to set the avenue route.')
        return
    end
    local survey = A.new({getElementPosition(player)}, getElementDimension(player), getElementInterior(player))
    -- A new site or explicit relocation must commit against exactly
    -- the field state read before acquiring the replacement position.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account or setAccountData(account,key,bytes)~=true
        or getAccountData(account,key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Site save not verified. Check status before retrying.'); return
    end
    Story.showSigns(player, nil, account)
end)

addCommandHandler('gsasignscapture', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local scooter = Vehicles.riddenBy(player, 'scooter')
    if not scooter or isPedDead(player) or not sameWorld(player, survey) or not sameWorld(scooter, survey) then
        tell(player, 'Ride your purchased campaign scooter at the survey site. /gsastoryscooter')
        return
    end
    local vx, vy, vz = getElementVelocity(scooter)
    if type(vx) ~= 'number' or type(vy) ~= 'number' or type(vz) ~= 'number' then
        tell(player, messages.frame_unavailable)
        return
    end
    local position = {getElementPosition(scooter)}
    local frame, reason = A.capture(survey, position, {vx * 50, vy * 50, vz * 50})
    if not frame then tell(player, messages[reason]); return end
    -- An exposure is successful only if the loaded field snapshot is still
    -- current and the same account can read back exactly the recorded bytes.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account or not setAccountData(account,key,bytes)
        or getAccountData(account,key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Capture save failed. Retry the exposure.'); return
    end
    if frame.pixel then
        tell(player, string.format('%s %s view saved.', frame.feature_id, frame.side))
    elseif frame.retake then
        local retry = frame.retake
        tell(player, string.format(
            'Glare obscured %s. Retake its %s view: east offset %.1f m, north offset %.1f m. Stop, then /gsasignscapture.',
            retry.feature_id, retry.side, retry.position[1] - position[1], retry.position[2] - position[2]))
    else
        tell(player, messages[frame.reason] or 'Image rejected. Reposition and retry.')
    end
end)

addCommandHandler('gsasignsreset', function(player, _, confirmation)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    if confirmation ~= 'confirm' then tell(player, 'Use /gsasignsreset confirm to clear exposures.'); return end
    if #survey.exposures == 0 then tell(player, 'No exposures to clear.'); return end
    survey.exposures, survey.redacted_through, survey.protection = {}, nil, nil
    -- A destructive reset must not discard a newer field snapshot or
    -- report success when read-back cannot verify the same account.
    local bytes=J.encode(survey)
    local saved=getPlayerAccount(player)==account and getAccountData(account,key)==expected
        and getPlayerAccount(player)==account and setAccountData(account,key,bytes)==true
        and getAccountData(account,key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Exposures cleared. Site kept.' or 'Reset not verified. Check status before retrying.')
end)

addCommandHandler('gsasignsredact', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local protected, reason = Custody.open(survey, survey.protection, digest)
    if not protected then
        tell(player, reason == 'offload_first' and 'Upload your photos at the site anchor before privacy review. /gsasignsoffload'
            or 'Protected photos could not be verified. Your field photos are kept.')
        return
    end
    local unverified='Review save failed. Check status before retrying.'
    -- Even an already-reviewed receipt must describe the same current
    -- account and exact field bytes, including after the expected read.
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account then tell(player,unverified); return end
    local count = #protected.exposures
    if (survey.redacted_through or 0) >= count then
        tell(player, 'Current protected images already reviewed.')
        return
    end
    survey.redacted_through = count
    local bytes = J.encode(survey)
    -- The recipe may only update the exact verified field/protected receipt.
    -- A successful API return without matching committed bytes is not approval.
    local saved = setAccountData(account,key,bytes)==true
        and getAccountData(account,key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Privacy mask applied to the protected synthetic images.' or unverified)
end)

addCommandHandler('gsasignsoffload', function(player)
    local survey,account,expected=activeSurvey(player)
    if not survey then return end
    local x,y,z=uploadPosition(player,survey)
    if not x or (x-survey.anchor[1])^2+(y-survey.anchor[2])^2>2.5^2 or math.abs(z-survey.anchor[3])>1.5 then
        showUploadPoint(player,survey);return
    end
    local protection,reason=Custody.seal(survey,digest)
    if not protection then
        tell(player,reason=='no_field_evidence' and 'Capture images before offloading.' or 'Offload could not be verified. Your field photos are kept.')
        return
    end
    -- A receipt or an already-protected response must refer to the same
    -- currently logged-in account and exact field bytes, after the read.
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account then
        tell(player,'Offload save not verified. Check status before retrying.'); return
    end
    if survey.protection and survey.protection.bytes==protection.bytes and survey.protection.digest==protection.digest then
        tell(player,'Current field photos already protected.');return
    end
    survey.protection=protection
    local bytes=J.encode(survey)
    if setAccountData(account,key,bytes)~=true or getAccountData(account,key)~=bytes
        or getPlayerAccount(player)~=account then
        tell(player,'Offload save not verified. Check status before retrying.');return
    end
    tell(player,string.format('Protected %d photos. Offload does not approve delivery.',#survey.exposures))
end)

addCommandHandler('gsasignsreview', function(player, _, ...)
    local n,mode=select('#',...),...
    local survey,account,expected=activeSurvey(player)
    if not survey then return end
    if n>1 or (n==1 and mode~='all' and mode~='prune-rejected') then
        tell(player,'Use /gsasignsreview all or prune-rejected.');return
    end
    local result,why=Custody.review(survey,survey.protection,digest,mode=='prune-rejected')
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account then return end
    if not result then
        tell(player,why=='offload_first' and 'Offload first. No protected photos reviewed.' or 'Protected photos could not be verified. No review.')
        return
    end
    local report=result.report
    tell(player,('Modeled sign selection: %d/%d usable sign images, %d pruned, %d controls, %d pending photos. No delivery or reward.'):format(
        report.usable_images,report.images,result.pruned_count,report.control_count,result.pending_count))
end)

addCommandHandler('gsasignsdeliver', function(player, _, ...)
    local n,language,recipe=select('#',...),...
    local lang=type(language)=='string' and language:lower() or 'en'
    local prune=(n==1 and lang=='prune-rejected') or (n==2 and (lang=='en' or lang=='pt') and recipe=='prune-rejected')
    if lang~='pt' then lang='en' end
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local scooter=Vehicles.riddenBy(player,'scooter')
    if isPedDead(player) or not sameWorld(player,survey) or (scooter and not sameWorld(scooter,survey)) then
        tell(player,'Return to the dimension and interior where you set the route.');return
    end
    local protected,reason=Custody.review(survey,survey.protection,digest,prune)
    if not protected then
        tell(player,reason=='offload_first' and 'Upload your photos at the site anchor before processing. /gsasignsoffload'
            or 'Protected photos could not be verified. Offload again; field photos are kept.')
        return
    end
    local outcome, qc = Story.deliver(player, A.contract_id, protected.report,
        {account=account,key=key,raw=expected})
    if outcome == 'settled' then
        tell(player, 'Act 1 complete.')
        Story.tellActOneUnlocks(player)
    elseif outcome == 'save_failed' then
        tell(player, 'Delivery save failed. The survey is kept. Retry delivery.')
    elseif qc then
        if outcome == 'qc_failed' then Story.tellOriginalResponse(player, 'HIST-04', 'failure', lang) end
        tell(player, messages[qc.reason])
        if protected.pending_count>0 then
            tell(player,string.format('%d photos still on the device. Offload before reviewing them.',protected.pending_count))
            showUploadPoint(player,survey)
        elseif outcome == 'qc_failed' and qc.reason == 'missing_features' and protected.report.next_station then
            -- The same protected report identifies the missing sign view. Do not
            -- send recollection guidance while newer field photos await upload.
            local station=protected.report.next_station
            local x,y=getElementPosition(scooter or player)
            Story.tellOriginalResponse(player, 'HIST-04', 'rework', lang)
            tell(player, string.format('%s %s view. East offset %.1f m, north offset %.1f m. /gsasignscapture',
                station.feature_id, station.side, station.position[1]-x, station.position[2]-y))
        end
    else
        tell(player, messages[outcome] or 'HIST-04 could not be delivered.')
    end
end)
