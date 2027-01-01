local Story, W, Vehicles, J = GSA.story, GSA.sidewalk, GSA.story_vehicles, GSA.codec
local key = 'gsa.story.hist03.survey.v1'
local Custody=GSA.sidewalk_story_custody
local function digest(bytes) return hash('sha256',bytes):lower() end

local function tell(player, message)
    outputChatBox('[GSA Sidewalk] ' .. message, player, 180, 230, 255)
end

local messages = {
    login_required = 'Log in to use the sidewalk survey.',
    invalid_save = 'Campaign save could not be loaded.',
    mission_locked = 'Deliver HIST-02 to unlock HIST-03.',
    available = 'Accept Accessible sidewalk with /gsastorystart hist-03.',
    completed = 'Accessible sidewalk has already been delivered.',
    format_invalid = 'Collect usable inventory images before delivery.',
    privacy_not_redacted = 'Review the current images with /gsasidewalkredact.',
    missing_features = 'Capture both passes for all eight sidewalk segments.',
    relative_rmse = 'Independent relative checks failed. Capture the published controls and retry.',
    image_quality = 'At least 80% of survey images must be usable. Slow down and recollect.'
}

local function activeAccount(player)
    local campaign, account, reason = Story.load(player, 'HIST-03')
    if campaign and campaign.state == 'active' then return account end
    if reason ~= 'player_required' then tell(player, messages[reason or campaign.state]) end
end

local function readSurvey(account)
    local raw = getAccountData(account, key)
    if not raw then return nil, 'Set the route with /gsasidewalksite in a clear, level area.' end
    local ok, survey = pcall(function() return W.restore(J.decode(raw)) end)
    if not ok then return nil, 'Survey save could not be loaded. /gsasidewalksite relocate starts over.' end
    return survey, nil, raw
end

local function activeSurvey(player)
    local account = activeAccount(player)
    if not account then return end
    local survey, reason, raw = readSurvey(account)
    if not survey then tell(player, reason); return end
    return survey, account, raw
end

local function sameWorld(player, survey)
    return getElementDimension(player) == survey.dimension and getElementInterior(player) == survey.interior
end

local function uploadPosition(player,survey)
    local bike=Vehicles.riddenBy(player,'bicycle')
    if isPedDead(player) or not sameWorld(player,survey) or (bike and not sameWorld(bike,survey)) then return nil end
    local x,y,z=getElementPosition(bike or player)
    return x,y,z
end
local function showUploadPoint(player,survey)
    local x,y,z=uploadPosition(player,survey)
    if not x then tell(player,'Return to the dimension and interior where you set the route.');return end
    tell(player,string.format('Upload point (site anchor): east %.1f m, north %.1f m, up %.1f m. /gsasidewalkoffload',
        survey.anchor[1]-x,survey.anchor[2]-y,survey.anchor[3]-z))
end

local function stationGuide(player, survey)
    local bike = Vehicles.riddenBy(player, 'bicycle')
    if not sameWorld(player, survey) or (bike and not sameWorld(bike, survey)) then
        tell(player, 'Return to the dimension and interior where you set the route.')
        return
    end
    local x, y = getElementPosition(bike or player)
    return function(position, pass, label)
        if position then
            tell(player, string.format('%s pass %d: east offset %.1f m, north offset %.1f m. /gsasidewalkcapture',
                label, pass, position[1] - x, position[2] - y))
        end
    end
end

local function segmentLabel(report)
    return report.next_segment and string.format('Sidewalk segment %02d', report.next_segment)
end

local function showRelativeComponents(player, report)
    if not report.width_rmse_m or not report.curb_height_rmse_m then return end
    tell(player, string.format('Independent checks: horizontal width RMSE %.3f m; signed curb height RMSE %.3f m.',
        report.width_rmse_m, report.curb_height_rmse_m))
end

function Story.showSidewalk(player, _, account)
    local survey, reason = readSurvey(account)
    if not survey then tell(player, reason); return end
    local report = W.inspect(survey)
    tell(player, string.format('%d/%d sidewalk segments, %d/%d usable images, %d/2 published controls.',
        report.feature_count, W.target_count, report.usable_images, report.images, report.control_count))
    if report.relative_rmse_m then
        tell(player, string.format('Independent relative RMSE %.3f m across %d width and height pairs (limit 0.20 m).',
            report.relative_rmse_m, report.check_pairs))
        showRelativeComponents(player, report)
    end
    if report.feature_count > 0 then
        tell(player, 'Use /gsasidewalkmeasure <1-8> to preview a paired segment.')
    end
    local guide = stationGuide(player, survey)
    if not guide then return end
    local protected=Custody.review(survey,survey.protection,digest)
    if protected then
        tell(player,string.format('Photos on device: %d. Protected: %d. Protected controls: %d/2.',
            protected.pending_count,protected.protected_count,protected.report.control_count))
    else
        tell(player,string.format('Photos on device: %d. No verified protected copy.',#survey.exposures))
    end
    guide(report.next_control, report.next_control_pass, 'Published control')
    guide(report.next_position, report.next_pass, segmentLabel(report))
    if report.feature_count == W.target_count then
        tell(player, 'Offload at the site anchor with /gsasidewalkoffload, review the images with /gsasidewalkredact and submit with /gsasidewalkdeliver.')
    end
end

addCommandHandler('gsasidewalksite', function(player, _, intent, locale, extra)
    local account = activeAccount(player)
    if not account then return end
    if not Story.siteIntent(player,'gsasidewalksite','HIST-03',intent,locale,extra,account,key,function() return readSurvey(account) end) then return end
    local expected=getAccountData(account,key)
    if expected and intent ~= 'relocate' then
        tell(player, 'Site already set. /gsasidewalksite relocate moves it here and discards exposures.')
        return
    end
    if getElementInterior(player) ~= 0 or isPedDead(player) or getPedOccupiedVehicle(player) or not isPedOnGround(player) then
        tell(player, 'Stand on foot outdoors on clear, level ground to set the route.')
        return
    end
    local survey = W.new({getElementPosition(player)}, getElementDimension(player), getElementInterior(player))
    -- A new site or explicit relocation must commit against exactly
    -- the field state read before acquiring the replacement position.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account or setAccountData(account,key,bytes)~=true
        or getAccountData(account,key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Site save not verified. Check status before retrying.'); return
    end
    Story.showSidewalk(player, nil, account)
end)

local capture_messages = {
    outside_station = 'Move to a camera station shown by /gsastory hist-03.',
    capture_limit = 'Exposure limit reached. /gsasidewalkreset confirm clears the capture log.',
    frame_unavailable = 'Camera position or motion unavailable.',
    motion_blur = 'Motion blurred this image. Slow down and try again.'
}

addCommandHandler('gsasidewalkcapture', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local bike = Vehicles.riddenBy(player, 'bicycle')
    if not bike or isPedDead(player) or not sameWorld(player, survey) or not sameWorld(bike, survey) then
        tell(player, 'Ride your purchased campaign bicycle at the survey site. /gsastorybike')
        return
    end
    local vx, vy, vz = getElementVelocity(bike)
    if type(vx) ~= 'number' or type(vy) ~= 'number' or type(vz) ~= 'number' then
        tell(player, capture_messages.frame_unavailable)
        return
    end
    local frame, reason = W.capture(survey, {getElementPosition(bike)}, {vx * 50, vy * 50, vz * 50})
    if not frame then tell(player, capture_messages[reason]); return end
    -- An exposure is successful only if the loaded field snapshot is still
    -- current and the same account can read back exactly the recorded bytes.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account or not setAccountData(account,key,bytes)
        or getAccountData(account,key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Capture save failed. Retry the exposure.'); return
    end
    if frame.pixel then
        tell(player, string.format('%s pass %d saved.', frame.feature_id, frame.pass))
    else
        tell(player, capture_messages[frame.reason] or 'Image rejected. Reposition and retry.')
    end
end)

addCommandHandler('gsasidewalkmeasure', function(player, _, argument)
    local survey = activeSurvey(player)
    if not survey then return end
    local segment = tonumber(argument)
    if not segment or segment < 1 or segment > W.target_count or segment % 1 ~= 0 then
        tell(player, string.format('Usage: /gsasidewalkmeasure <1-%d>', W.target_count))
        return
    end
    local feature, controls, position, pass = W.measurement(survey, segment)
    if not feature then
        local guide = stationGuide(player, survey)
        if guide then guide(position, pass, string.format('Sidewalk segment %02d', segment)) end
        return
    end
    local status = controls == 2 and 'adjusted' or 'provisional'
    tell(player, string.format('Synthetic preview %02d (%s, %d/2 controls): clear width %.2f m; curb height %.2f m. Not a QC result.',
        segment, status, controls, feature.width_m, feature.curb_height_m))
end)

addCommandHandler('gsasidewalkreset', function(player, _, confirmation)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    if confirmation ~= 'confirm' then tell(player, 'Use /gsasidewalkreset confirm to clear exposures.'); return end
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

addCommandHandler('gsasidewalkredact', function(player)
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local protected, reason = Custody.open(survey, survey.protection, digest)
    if not protected then
        tell(player, reason == 'offload_first' and 'Upload your photos at the site anchor before privacy review. /gsasidewalkoffload'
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

addCommandHandler('gsasidewalkoffload', function(player)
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

-- Read-only Office recipe comparison, bound to the exact protected field revision.
addCommandHandler('gsasidewalkreview', function(player, _, ...)
    local n,mode=select('#',...),...
    local survey,account,expected=activeSurvey(player)
    if not survey then return end
    if n>1 or (n==1 and mode~='all' and mode~='prune-rejected') then
        tell(player,'Use /gsasidewalkreview all or prune-rejected.');return
    end
    local result,why=Custody.review(survey,survey.protection,digest,mode=='prune-rejected')
    if getPlayerAccount(player)~=account or getAccountData(account,key)~=expected
        or getPlayerAccount(player)~=account then return end
    if not result then
        tell(player,why=='offload_first' and 'Offload first. No protected photos reviewed.' or 'Protected photos could not be verified. No review.')
        return
    end
    local report=result.report
    tell(player,('Modeled survey selection: %d/%d usable survey images, %d pruned, %d controls, %d pending photos. No delivery or reward.'):format(
        report.usable_images,report.images,result.pruned_count,report.control_count,result.pending_count))
end)

addCommandHandler('gsasidewalkdeliver', function(player, _, ...)
    local n,mode=select('#',...),...
    local prune=n==1 and mode=='prune-rejected'
    local survey, account, expected = activeSurvey(player)
    if not survey then return end
    local bike=Vehicles.riddenBy(player,'bicycle')
    if not sameWorld(player,survey) or (bike and not sameWorld(bike,survey)) then
        tell(player,'Return to the dimension and interior where you set the route.');return
    end
    local protected,reason=Custody.review(survey,survey.protection,digest,prune)
    if not protected then
        tell(player,reason=='offload_first' and 'Upload your photos at the site anchor before processing. /gsasidewalkoffload'
            or 'Protected photos could not be verified. Offload again; field photos are kept.')
        return
    end
    local report=protected.report
    local outcome, qc = Story.deliver(player, W.contract_id, report,
        {account=account,key=key,raw=expected})
    if outcome == 'settled' then
        tell(player, 'Delivered HIST-03. Scooter purchase eligibility and HIST-04 unlocked.')
    elseif outcome == 'save_failed' then
        tell(player, 'Delivery save failed. The survey is kept. Retry delivery.')
    elseif qc then
        if outcome == 'qc_failed' then Story.tellOriginalResponse(player, 'HIST-03', 'failure') end
        tell(player, messages[qc.reason])
        if protected.pending_count>0 and (qc.reason=='missing_features' or qc.reason=='relative_rmse' or qc.reason=='image_quality') then
            local field_report=W.inspect(survey)
            if field_report.feature_count>report.feature_count or field_report.control_count>report.control_count or field_report.usable_images>report.usable_images then
                tell(player,string.format('%d photos still on the device. Offload before reviewing them.',protected.pending_count))
                showUploadPoint(player,survey)
                return
            end
        end
        if qc.reason == 'missing_features' and report.next_position then
            -- Only advise recollection when all current field photos are protected
            -- and the existing review identifies an actual missing view.
            if outcome == 'qc_failed' and protected.pending_count == 0 then
                Story.tellOriginalResponse(player, 'HIST-03', 'rework')
            end
            local guide = stationGuide(player, survey)
            if guide then guide(report.next_position, report.next_pass, segmentLabel(report)) end
        elseif qc.reason == 'relative_rmse' then
            showRelativeComponents(player, report)
            if report.next_control then
                local guide = stationGuide(player, survey)
                if guide then guide(report.next_control, report.next_control_pass, 'Published control') end
            end
        end
    else
        tell(player, messages[outcome] or 'HIST-03 could not be delivered.')
    end
end)

-- Standalone reference lesson: never read a player survey, account or campaign.
addCommandHandler('gsasidewalkrelative', function(player, _, locale, selected)
    if not isElement(player) or getElementType(player)~='player' then return end
    local examples = W.reference_relative_examples()
    local index = tonumber(selected)
    if (locale and locale~='en' and locale~='pt') or (selected and
        (not index or index~=math.floor(index) or index<1 or index>#examples)) then
        return tell(player, 'Use /gsasidewalkrelative [en|pt] [1-5].')
    end
    local pt = locale=='pt'
    local function number(value, decimals)
        if value==nil then return pt and 'ausente' or 'missing' end
        local text=string.format('%.'..decimals..'f',value)
        return pt and (text:gsub('%.',',')) or text
    end
    tell(player, pt and 'Somente exercício: checagens ENU fictícias, sem entrega de campanha.'
        or 'Practice only: fictional ENU checks, not a survey or campaign delivery.')
    local labels = pt and {common_shift='Translação comum', at_threshold='No limite inclusivo de 0,20 m',
        curb_height_reversed='Altura do meio-fio invertida (com sinal)', one_missing_endpoint='Um ponto ausente',
        no_complete_pair='Nenhum par completo'} or {common_shift='Shared position shift',
        at_threshold='At the inclusive 0.20 m limit', curb_height_reversed='Curb height reversed (signed)',
        one_missing_endpoint='One missing endpoint', no_complete_pair='No complete pair'}
    for i, example in ipairs(examples) do
        if not index or i==index then
            local r=example.result
            local state = pt and ({passed='passa',failed='não passa'})[r.state] or r.state
            local result=r.relative_rmse_m and string.format('RMSE %s m (%s)',number(r.relative_rmse_m,3),state)
                or (pt and 'dados insuficientes (sem RMSE)' or 'insufficient data (no RMSE)')
            tell(player, string.format(pt and '%s: %d par(es); %s.' or '%s: %d pair(s); %s.',
                labels[example.id],r.evaluated_pairs,result))
            if index then
                local parts=W.reference_relative_components(example.measured_enu_m)
                for _, part in ipairs({{'width_m','Width','Largura'},{'height_m','Signed curb height','Altura do meio-fio com sinal'}}) do
                    local row=parts[part[1]]
                    local measured=number(row.measured_m,2)..(row.measured_m~=nil and ' m' or '')
                    tell(player,string.format(pt and '%s: referência %s m; medida %s.' or '%s: reference %s m; measured %s.',
                        pt and part[3] or part[2],number(row.reference_m,2),measured))
                end
            end
        end
    end
    tell(player, pt and 'Largura é distância horizontal; altura é diferença Up com sinal. Mantenha checagens independentes fora do ajuste.'
        or 'Width is horizontal distance; curb height is signed Up difference. Keep independent checks out of adjustment.')
    tell(player, pt and 'Passar uma métrica não dispensa os oito segmentos ou as demais exigências.'
        or 'Passing one metric does not waive the eight-segment inventory or other delivery checks.')
end)
