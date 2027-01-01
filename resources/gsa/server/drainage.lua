-- Drainage gameplay accepts player actions and reads observations from server state.
local Story, D, J = GSA.story, GSA.drainage, GSA.codec
local Custody = GSA.drainage_story_custody
local survey_key = 'gsa.story.hist02.survey.v1'
local clock_unavailable = 'The rain clock could not be verified. Retry without losing any exposures.'

local function tell(player, message)
    outputChatBox('[GSA Drainage] ' .. message, player, 180, 230, 255)
end

local access_messages = {
    login_required = 'Log in to save the drainage survey.',
    invalid_save = 'Campaign save could not be loaded.',
    mission_locked = 'Deliver HIST-01 to unlock Lost storm drains.',
    available = 'Accept Lost storm drains with /gsastorystart hist-02.',
    completed = 'Lost storm drains has already been delivered.'
}

local function active(player)
    local campaign, account, reason = Story.load(player, 'HIST-02')
    if campaign and campaign.state == 'active' then return campaign, account end
    if reason ~= 'player_required' then tell(player, access_messages[reason or campaign.state]) end
end

local function weatherModel(campaign)
    local saved = campaign.drainage_calendar
    if campaign.variant == 'ordinary' and type(saved) == 'table' and saved.version == 2 then
        return D.captured_weather_model
    end
end

local function timedWeather(player)
    local session = GSA.drainage_calendar_session
    if session then return session.wet(player) end
end

local function loadSurvey(account, campaign)
    local raw = getAccountData(account, survey_key)
    if not raw then return nil, 'Set the route with /gsadrainsite in a clear, level area.' end
    local ok, survey = pcall(function() return D.restore(J.decode(raw), campaign.variant) end)
    if not ok or survey.weather_model ~= weatherModel(campaign) then
        return nil, 'Drainage survey could not be loaded. Use /gsadrainsite relocate to start over.'
    end
    return survey, nil, raw
end

local function activeSurvey(player)
    local campaign, account = active(player)
    if not campaign then return end
    local survey, reason, raw = loadSurvey(account, campaign)
    if not survey then tell(player, reason); return end
    return survey, account, raw
end

local function onFoot(player)
    return not isPedDead(player) and not getPedOccupiedVehicle(player)
end

local function sameWorld(player, survey)
    return getElementDimension(player) == survey.dimension and getElementInterior(player) == survey.interior
end

local function digest(bytes)
    local value = hash('sha256', bytes)
    return type(value) == 'string' and value:lower() or nil
end

-- The synthetic portable route uses its setup anchor as the declared upload
-- point, separate from sampling stations and from the Office review action.
local function atUploadPoint(player, survey)
    if not onFoot(player) or not sameWorld(player, survey) then return false end
    local x,y,z = getElementPosition(player)
    return (x-survey.anchor[1])^2 + (y-survey.anchor[2])^2 <= 2.5^2
        and math.abs(z-survey.anchor[3]) <= 1.5
end

local function showUploadPoint(player, survey)
    if not sameWorld(player, survey) then
        tell(player, 'Return to the dimension and interior where you set the route to offload.')
        return
    end
    local x,y,z = getElementPosition(player)
    tell(player, string.format('Upload point (site anchor): east %.1f m, north %.1f m, up %.1f m. /gsadrainoffload',
        survey.anchor[1]-x,survey.anchor[2]-y,survey.anchor[3]-z))
end

local function showNextView(player, survey, report)
    if not sameWorld(player, survey) then
        tell(player, 'Return to the dimension and interior where you set the route.')
        return
    end
    if not report.next_position then return end
    local x, y, z = getElementPosition(player)
    tell(player, string.format('Next %s view for %s: east offset %.1f m, north offset %.1f m, up offset %.1f m. /gsadraincapture',
        report.next_side, report.next_feature_id, report.next_position[1] - x, report.next_position[2] - y,
        report.next_position[3] - z))
end

function Story.showDrainage(player, campaign, account)
    local survey, reason = loadSurvey(account, campaign)
    if not survey then tell(player, reason); return end
    local report = D.inspect(survey)
    local weather = campaign.variant == 'calm' and 'calm and dry'
        or (report.raining and 'raining' or 'rain forecast after the first two exposures')
    if survey.weather_model then
        local wet = timedWeather(player)
        weather = wet == nil and 'rain clock unverified' or (wet and 'raining for this survey' or 'dry')
    end
    tell(player, string.format('%d/%d drains, %d/%d usable views, %s, %s exposure.',
        report.feature_count, D.target_count, report.usable_images, report.images, weather, survey.exposure))
    if report.absolute_rmse_m then
        tell(player, string.format('Independent 3D check RMSE %.3f m (%d checks).',
            report.absolute_rmse_m, report.checkpoint_count))
    end
    local protected = Custody.review(survey, survey.protection, digest)
    if protected then
        tell(player,string.format('Photos on device: %d. Protected: %d. Protected reconstructed drains: %d/12.',
            protected.pending_count,protected.protected_count,protected.report.feature_count))
    else
        tell(player,string.format('Photos on device: %d. No verified protected copy.',#survey.exposures))
    end
    showNextView(player, survey, report)
    if report.feature_count >= math.ceil(D.target_count * 0.90) then
        tell(player, 'Offload at the site anchor with /gsadrainoffload, review with /gsadrainredact, then submit with /gsadraindeliver.')
    end
end

addCommandHandler('gsadrainsite', function(player, _, intent, locale, extra)
    local campaign, account = active(player)
    if not campaign then return end
    if not Story.siteIntent(player,'gsadrainsite','HIST-02',intent,locale,extra,account,survey_key,function() return loadSurvey(account,campaign) end) then return end
    local expected=getAccountData(account,survey_key)
    if expected and intent ~= 'relocate' then
        tell(player, 'Site already set. Use /gsadrainsite relocate to move it here and discard exposures.')
        return
    end
    if not onFoot(player) then tell(player, 'Set up the route on foot.'); return end
    local model = weatherModel(campaign)
    if model and timedWeather(player) == nil then tell(player, clock_unavailable); return end
    local survey = D.new({getElementPosition(player)}, getElementDimension(player),
        getElementInterior(player), campaign.variant, nil, model)
    -- A new site or explicit relocation must commit against exactly
    -- the field state read before acquiring the replacement position.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account or setAccountData(account,survey_key,bytes)~=true
        or getAccountData(account,survey_key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Site save not verified. Check status before retrying.'); return
    end
    Story.showDrainage(player, campaign, account)
end)

addCommandHandler('gsadrainexposure', function(player, _, exposure)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    if exposure ~= 'short' and exposure ~= 'standard' then
        tell(player, 'Usage: /gsadrainexposure [standard|short]')
        return
    end
    local unverified='Exposure setting could not be saved or verified. Check status before retrying.'
    -- This field also contains all previous observations and custody.
    -- A stale setting change must never replace a newer capture log.
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account then tell(player,unverified); return end
    if survey.exposure == exposure then tell(player, 'Exposure is already set to ' .. exposure .. '.'); return end
    survey.exposure = exposure
    local bytes=J.encode(survey)
    local saved=setAccountData(account,survey_key,bytes)==true
        and getAccountData(account,survey_key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Camera exposure set to ' .. exposure .. '.' or unverified)
end)

local capture_messages = {
    outside_station = 'Move to the camera station shown by /gsastory hist-02.',
    capture_limit = 'Exposure limit reached. Use /gsadrainreset confirm to start a fresh capture log.',
    frame_unavailable = 'Camera position or motion unavailable.',
    rain_blur = 'Rain blurred this view. Slow down or use /gsadrainexposure short and recollect.',
    motion_blur = 'Motion blurred this view. Stop or slow down and retry.'
}

addCommandHandler('gsadraincapture', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    if not sameWorld(player, survey) or not onFoot(player) then
        tell(player, 'Use the camera on foot at the survey site.')
        return
    end
    local vx, vy, vz = getElementVelocity(player)
    if type(vx) ~= 'number' or type(vy) ~= 'number' or type(vz) ~= 'number' then
        tell(player, capture_messages.frame_unavailable)
        return
    end
    local wet
    if survey.weather_model then
        wet = timedWeather(player)
        if wet == nil then tell(player, clock_unavailable); return end
    end
    local frame, reason = D.capture(survey, {getElementPosition(player)}, {vx * 50, vy * 50, vz * 50}, wet)
    if not frame then tell(player, capture_messages[reason]); return end
    -- Only report a recorded exposure when the same account can read
    -- exactly the new bytes derived from its still-current field snapshot.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account or not setAccountData(account,survey_key,bytes)
        or getAccountData(account,survey_key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Capture save failed. Retry the exposure.')
        return
    end
    if frame.ray then
        tell(player, frame.feature_id .. ' ' .. frame.side .. ' view saved.')
    else
        tell(player, capture_messages[frame.reason] or 'View rejected. Reposition and retry.')
    end
    if survey.variant == 'ordinary' and not survey.weather_model and #survey.exposures == 2 then
        tell(player, 'Rain is starting. Slow down or shorten exposure to keep images usable.')
    end
end)

addCommandHandler('gsadrainreset', function(player, _, confirmation)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    if confirmation ~= 'confirm' then tell(player, 'Use /gsadrainreset confirm to clear saved exposures.'); return end
    if #survey.exposures == 0 then tell(player, 'No saved exposures to clear.'); return end
    survey.exposures, survey.redacted_through, survey.protection = {}, nil, nil
    -- A destructive reset must not discard a newer field snapshot or
    -- report success when read-back cannot verify the same account.
    local bytes=J.encode(survey)
    local saved=getPlayerAccount(player)==account and getAccountData(account,survey_key)==expected
        and getPlayerAccount(player)==account and setAccountData(account,survey_key,bytes)==true
        and getAccountData(account,survey_key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Exposures cleared. Survey site kept.' or 'Reset not verified. Check status before retrying.')
end)

addCommandHandler('gsadrainoffload', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    if not atUploadPoint(player, survey) then showUploadPoint(player, survey); return end
    local protection, reason = Custody.seal(survey,digest)
    if not protection then
        tell(player,reason == 'no_field_evidence' and 'Capture views before offloading.' or 'Offload could not be verified. Your field photos are kept.')
        return
    end
    -- A receipt or an already-protected response must refer to the same
    -- currently logged-in account and exact field bytes, after the read.
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account then
        tell(player,'Offload save not verified. Check status before retrying.'); return
    end
    if survey.protection and survey.protection.bytes == protection.bytes
        and survey.protection.digest == protection.digest then
        tell(player,'Current field photos already protected.')
        return
    end
    survey.protection=protection
    local bytes=J.encode(survey)
    if setAccountData(account,survey_key,bytes)~=true or getAccountData(account,survey_key)~=bytes
        or getPlayerAccount(player)~=account then
        tell(player,'Offload save not verified. Check status before retrying.')
        return
    end
    tell(player,string.format('Protected %d photos. Offload does not approve delivery.',#survey.exposures))
end)

addCommandHandler('gsadrainredact', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local protected, reason = Custody.open(survey, survey.protection, digest)
    if not protected then
        tell(player, reason == 'offload_first' and 'Upload your photos at the site anchor before privacy review. /gsadrainoffload'
            or 'Protected photos could not be verified. Your field photos are kept.')
        return
    end
    local unverified='Privacy review save failed. Check status before retrying.'
    -- Even an already-reviewed receipt must describe the same current
    -- account and exact field bytes, including after the expected read.
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account then tell(player,unverified); return end
    local count = #protected.exposures
    if (survey.redacted_through or 0) >= count then
        tell(player, 'Current protected views already reviewed.')
        return
    end
    survey.redacted_through = count
    local bytes = J.encode(survey)
    -- The recipe may only update the exact verified field/protected receipt.
    -- A successful API return without matching committed bytes is not approval.
    local saved = setAccountData(account,survey_key,bytes)==true
        and getAccountData(account,survey_key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Privacy mask applied to the protected synthetic thumbnails.' or unverified)
end)

local delivery_messages = {
    format_invalid = 'No valid inventory bundle. Collect usable views of the drains.',
    privacy_not_redacted = 'Review the current thumbnails with /gsadrainredact before delivery.',
    missing_features = 'Survey at least 11 of the 12 drains with paired views.',
    absolute_rmse = 'At least three independent checks and 3D RMSE at or below 2 m are required.',
    image_quality = 'At least 80% of views must be usable. Recollect at lower speed or with shorter exposure.'
}

local function showImageRecovery(player, report, pending_count)
    if pending_count > 0 then
        tell(player,string.format('%d photos still on the device. Offload them before assessing further capture needs.',pending_count))
        return
    end
    local needed = D.usable_views_needed(report)
    local count = string.format('%d/%d usable views.', report.usable_images, report.images)
    if needed > D.capture_limit - report.images then
        tell(player, count .. ' Not enough capture slots left to reach 80%. /gsadrainreset confirm clears all exposures but keeps the site.')
    else
        local noun = needed == 1 and 'view' or 'views'
        tell(player, string.format('%s Capture at least %d more usable %s without further rejections. Offload again before review.', count, needed, noun))
    end
end

local function recipeName(recipe)
    return recipe==nil or recipe=='all' or recipe=='prune-rejected'
end

-- Preview is read-only and never creates an upload or starts settlement.
addCommandHandler('gsadrainreview',function(player,_,recipe,extra)
    local survey=activeSurvey(player)
    if not survey then return end
    if extra or not recipeName(recipe) then
        tell(player,'Usage: /gsadrainreview [all|prune-rejected]')
        return
    end
    if not sameWorld(player,survey) then
        tell(player,'Return to the dimension and interior where you set the route.')
        return
    end
    local review,reason=Custody.review(survey,survey.protection,digest,recipe)
    if not review then
        tell(player,reason=='offload_first' and 'Upload your photos at the site anchor before processing. /gsadrainoffload'
            or 'Protected photos could not be verified. Offload again; field photos are kept.')
        return
    end
    local report=review.report
    tell(player,string.format('Office %s: %d/%d selected views usable (%.1f%%). %d protected, %d pending. %d/12 reconstructed drains. No delivery or reward.',
        review.recipe,report.usable_images,report.images,100*report.valid_image_fraction,review.protected_count,review.pending_count,report.feature_count))
end)

addCommandHandler('gsadraindeliver', function(player, _, language, recipe, extra)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local lang = language and language:lower() or 'en'
    if extra or not recipeName(recipe) or (lang ~= 'en' and lang ~= 'pt') then
        tell(player, 'Usage: /gsadraindeliver [en|pt] [all|prune-rejected]')
        return
    end
    if not sameWorld(player, survey) then
        tell(player,'Return to the dimension and interior where you set the route.')
        return
    end
    local protected, reason = Custody.review(survey,survey.protection,digest,recipe)
    if not protected then
        if reason == 'offload_first' then
            tell(player,'Upload your photos at the site anchor before processing. /gsadrainoffload')
        else
            tell(player,'Protected photos could not be verified. Offload again; field photos are kept.')
        end
        return
    end
    local report, office_frames = protected.report, protected.frames
    local outcome, qc = Story.deliver(player, D.contract_id, report,
        {account=account,key=survey_key,raw=expected})
    if outcome == 'settled' then
        Story.tellDrainageOfficeVoice(player, true, lang)
        tell(player, 'Delivered HIST-02. Bicycle purchase eligibility and HIST-03 unlocked.')
    elseif outcome == 'save_failed' then
        tell(player, 'Delivery save failed. The survey is kept. Retry delivery.')
    elseif qc then
        if outcome == 'qc_failed' then Story.tellOriginalResponse(player, 'HIST-02', 'failure', lang) end
        if qc.reason == 'image_quality' then
            for _, frame in ipairs(office_frames) do
                if frame.reason == 'rain_blur' then
                    Story.tellDrainageOfficeVoice(player, false, lang)
                    break
                end
            end
        end
        tell(player, delivery_messages[qc.reason] or 'Drainage bundle failed quality checks.')
        if qc.reason == 'image_quality' then
            showImageRecovery(player, report, protected.pending_count)
        elseif qc.reason == 'missing_features' then
            local field_report = D.inspect(survey)
            if field_report.feature_count >= math.ceil(D.target_count * 0.90) and protected.pending_count > 0 then
                showUploadPoint(player, survey)
            else
                if outcome == 'qc_failed' and protected.pending_count == 0 and field_report.next_position then
                    Story.tellOriginalResponse(player, 'HIST-02', 'rework', lang)
                end
                showNextView(player, survey, field_report)
            end
        end
    else
        tell(player, access_messages[outcome] or 'HIST-02 could not be delivered.')
    end
end)

-- Original quote arithmetic rehearsal, not a port payout or deadline.
addCommandHandler('gsadrainquotepractice',function(player, _, language)
    if not isElement(player) or getElementType(player)~='player' then return end
    if language and language~='en' and language~='pt' then
        return tell(player,'Use /gsadrainquotepractice [en|pt].')
    end
    local pt=language=='pt'
    tell(player,pt and 'Exercício do orçamento original, sem crédito de campanha. Aceite às 22h; prazo às 04h; expiração após 05h30, no dia seguinte.'
        or 'Original quote practice, no campaign credit. Accept at 22:00; due 04:00; expires after 05:30 the next day.')
    local labels=pt and {'No prazo, qualidade excelente','Um segundo atrasado','Uma hora atrasado',
        'No instante da expiração','Um segundo após expirar','Uma hora atrasado, qualidade 0,5','Pedido parcial'}
        or {'At due time, excellent quality','One second late','One hour late',
        'At the expiry instant','One second past expiry','One hour late, quality 0.5','Partial request'}
    for i, example in ipairs(D.original_quote_examples()) do
        local r=example.result
        local suffix=''
        if not r.eligible then suffix=r.expired and (pt and ' (expirado)' or ' (expired)')
            or (pt and ' (parcial não permitido)' or ' (partial not permitted)') end
        tell(player,string.format(pt and '%s: %d Coords, %d XP, reputação %+d, %d estrelas%s.'
            or '%s: %d Coords, %d XP, reputation %+d, %d stars%s.',
            labels[i],r.coords,r.xp,r.reputation,r.stars,suffix))
    end
    tell(player,pt and 'A multa por atraso reduz Coords, não XP. Qualidade é a média das margens de CQ; as regras e recompensas desta versão não mudam.'
        or 'Late penalties reduce Coords, not XP. Quality is the average of QC margins; this port’s rules and rewards are unchanged.')
end)

-- The original two-pass witness and a separate in-memory port replay.
addCommandHandler('gsadraintwopass',function(player, _, language, extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    if extra or (language and language~='en' and language~='pt') then
        return tell(player,'Use /gsadraintwopass [en|pt].')
    end
    local pt=language=='pt'
    local ref=D.original_two_pass_reference()
    local baseline=ref.east[1]-ref.west[1]
    local example=D.two_pass_practice()
    if example.first.result.reason~='missing_features' or example.second.result.status~='approved'
        or example.earlier.result.reason~='missing_features' then
        return tell(player,pt and 'O exercício não atingiu os resultados esperados; tente novamente após atualização.'
            or 'The practice did not reach the expected results; retry after an update.')
    end
    tell(player,pt and 'Exercício de duas passadas, sem crédito de campanha. Referência do jogo original: carrinho de mão.'
        or 'Two-pass practice, no campaign credit. Original game reference: handcart.')
    tell(player,string.format(pt and 'Original: plataformas a %.1f m oeste e %.1f m leste, ambas %.0f m ao sul; base %.1f m.'
        or 'Original: platform positions %.1f m west and %.1f m east, both %.0f m south; %.1f m baseline.',
        math.abs(ref.west[1]),ref.east[1],math.abs(ref.west[2]),baseline))
    tell(player,pt and 'São posições da plataforma, não centros de câmera. Uma passada: falta paralaxe; depois da chuva e da segunda passada: aprovado.'
        or 'These are platform positions, not camera centers. One pass: needs parallax; after rain and the second pass: approved.')
    tell(player,string.format(pt and 'Modelo portátil sintético MTA, primeira passada seca: %d/%d vistas utilizáveis, %d/%d drenos reconstruídos; falta inventário.'
        or 'MTA synthetic handheld model, dry first pass: %d/%d usable views, %d/%d reconstructed drains; missing inventory.',
        example.first.usable_images,example.first.images,example.first.feature_count,D.target_count))
    tell(player,string.format(pt and 'Segunda passada na chuva, exposição curta: %d/%d vistas utilizáveis, %d/%d drenos; %d verificações, RMSE 3D %.3f m; aprovado.'
        or 'Wet second pass, short exposure: %d/%d usable views, %d/%d drains; %d checks, 3D RMSE %.3f m; approved.',
        example.second.usable_images,example.second.images,example.second.feature_count,D.target_count,
        example.second.checkpoint_count,example.second.absolute_rmse_m))
    tell(player,string.format(pt and 'O original registrou %d amostras de RMSE. O exemplo MTA usa %d; não é um novo mínimo. A revisão anterior permanece com %d drenos. Nenhum dado real ou salvamento foi alterado.'
        or 'The original recorded %d RMSE samples. The MTA example uses %d; neither is a new minimum. The earlier review still has %d drains. No live data or save changed.',
        ref.original_check_samples,example.second.checkpoint_count,example.earlier.feature_count))
end)
