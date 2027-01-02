-- Account-backed campaign entry. Story delivery is callable only by server Lua.
local P, J, Q, A = GSA.progression, GSA.codec, GSA.story_images, GSA.story_survey
local B, Custody = GSA.story_bundle, GSA.story_photo_custody
local Story = {}
GSA.story = Story

local keys = {['HIST-01'] = 'gsa.story.hist01.v1', ['HIST-02'] = 'gsa.story.hist02.v1',
    ['HIST-03'] = 'gsa.story.hist03.v1', ['HIST-04'] = 'gsa.story.hist04.v1'}
local products = {
    [GSA.drainage.contract_id] = {mission = 'HIST-02', evaluate = GSA.drainage.evaluate},
    [GSA.sidewalk.contract_id] = {mission = 'HIST-03', evaluate = GSA.sidewalk.evaluate},
    [GSA.signs.contract_id] = {mission = 'HIST-04', evaluate = GSA.signs.evaluate}
}
local required_platforms = {['HIST-03'] = 'bicycle', ['HIST-04'] = 'scooter'}
local survey_key = 'gsa.story.hist01.survey.v1'

local function readCampaign(account, mission_id, variant)
    local raw = getAccountData(account, keys[mission_id])
    if not raw then return P.new(variant, mission_id), raw end
    local ok, campaign = pcall(P.restore, raw)
    if ok and campaign.mission_id == mission_id then return campaign, raw end
end

function Story.load(player, mission_id, variant)
    mission_id, variant = mission_id or 'HIST-01', variant or 'ordinary'
    if not isElement(player) or getElementType(player) ~= 'player' then
        return nil, nil, 'player_required'
    end
    local account = getPlayerAccount(player)
    if not account or isGuestAccount(account) then
        return nil, nil, 'login_required'
    end
    local previous, prerequisite = nil, P.prerequisite(mission_id)
    if prerequisite then
        local predecessor, predecessor_account, reason = Story.load(player, prerequisite)
        if not predecessor then return nil, nil, reason end
        if predecessor_account ~= account then return nil, nil, 'login_required' end
        previous = predecessor
        if not P.is_unlocked(mission_id, previous) then return nil, nil, 'mission_locked' end
    end
    local campaign, raw = readCampaign(account, mission_id, variant)
    if not campaign then return nil, nil, 'invalid_save' end
    return campaign, account, nil, previous, raw
end

-- The persisted bytes are the authority for acceptance, settlement and
-- the local forecast. A true API acknowledgement alone is not a receipt.
local function currentEvidence(player, account, evidence)
    return not evidence or (evidence.account == account
        and getPlayerAccount(player) == account
        and getAccountData(account, evidence.key) == evidence.raw
        and getPlayerAccount(player) == account)
end

local function saveCampaign(account, campaign, expected, player, evidence)
    local key = keys[campaign.mission_id]
    local bytes = J.encode(campaign)
    return (not player or getPlayerAccount(player) == account)
        and getAccountData(account, key) == expected
        and (not player or getPlayerAccount(player) == account)
        and currentEvidence(player, account, evidence)
        and setAccountData(account, key, bytes) == true
        and getAccountData(account, key) == bytes
        and (not player or getPlayerAccount(player) == account)
end

local function loadCampaign(player, variant)
    return Story.load(player, 'HIST-01', variant)
end

-- Story Dispatch and paid commissions use the original single-contract
-- acceptance boundary. Read the existing desks, without closing their jobs.
local function paidDeskBlock(account)
    local city = GSA.drainage_commission
    if city and city.active_paid then
        local active = city.active_paid(account)
        if active == nil then return 'invalid_paid_city_hall' end
        if active then return 'paid_city_hall_active' end
    end
    local university = GSA.university_commission
    if university and university.active_paid then
        local active = university.active_paid(account)
        if active == nil then return 'invalid_paid_university' end
        if active then return 'paid_university_active' end
    end
end

-- Future HIST-05 acceptance authority. Capture the genuine Act 1 and
-- purchase receipts, not a client assertion or a practice result. The
-- trusted host must validate again immediately before creating an
-- assignment. Nothing here creates a mission or affects the paid desks.
function Story.busAcceptanceGate(player)
    if not isElement(player) or getElementType(player)~='player' then return nil,'player_required' end
    local account=getPlayerAccount(player)
    if not account or isGuestAccount(account) then return nil,'login_required' end
    local receipt_keys={keys['HIST-01'],keys['HIST-02'],keys['HIST-03'],keys['HIST-04'],
        'gsa.story.bicycle.v1','gsa.story.scooter.v1','gsa.story.car.v1'}
    local function snapshot()
        if getPlayerAccount(player)~=account then return nil end
        local raw={}
        for i,key in ipairs(receipt_keys) do
            local value=getAccountData(account,key)
            if getPlayerAccount(player)~=account then return nil end
            if value==nil then value=false end
            raw[i]=value
        end
        return J.encode(raw)
    end
    local function eligibility()
        local before=snapshot()
        if not before then return nil,'login_required' end
        local act,owner,reason=Story.load(player,'HIST-04')
        if getPlayerAccount(player)~=account or (act and owner~=account) then return nil,'login_required' end
        if not act then return nil,reason end
        if act.state~='completed' then return nil,'mission_locked' end
        local shop,shop_owner,shop_reason=GSA.story_shop.inspect(player,'car')
        if getPlayerAccount(player)~=account or (shop and shop_owner~=account) then return nil,'login_required' end
        if not shop then return nil,shop_reason end
        if not shop.owned or not shop.eligible then return nil,'car_required' end
        -- Missing desk readers must not authorize a second contract.
        local city,university=GSA.drainage_commission,GSA.university_commission
        if not city or type(city.active_paid)~='function' then return nil,'invalid_paid_city_hall' end
        if not university or type(university.active_paid)~='function' then return nil,'invalid_paid_university' end
        local busy=paidDeskBlock(account)
        if getPlayerAccount(player)~=account then return nil,'login_required' end
        if busy then return nil,busy end
        if snapshot()~=before or getPlayerAccount(player)~=account then return nil,'eligibility_changed' end
        return before
    end
    local evidence,why=eligibility()
    if not evidence then return nil,why end
    return {validate=function()
        local current,reason=eligibility()
        if not current then return false,reason end
        if current~=evidence then return false,'eligibility_changed' end
        return true,account
    end}
end

function Story.start(player, variant, mission_id)
    variant = variant or 'ordinary'
    if variant ~= 'ordinary' and variant ~= 'calm' then return 'invalid_variant' end
    local campaign, account, reason, previous, raw = Story.load(player, mission_id, variant)
    if not campaign then return reason end
    local platform = required_platforms[campaign.mission_id]
    if platform then
        local shop, shop_account, shop_reason = GSA.story_shop.inspect(player, platform)
        if not shop then return shop_reason end
        -- Ownership is valid only for the same account whose campaign is loaded.
        if shop_account ~= account or getPlayerAccount(player) ~= account then return 'login_required' end
        if not shop.owned then return platform .. '_required' end
    end
    if campaign.state == 'available' then
        local busy = paidDeskBlock(account)
        if busy then return busy end
    end
    local outcome = P.start(campaign, previous)
    if outcome == 'started' then
        local timer = GSA.drainage_calendar_session
        if timer and campaign.mission_id == 'HIST-02' and campaign.variant == 'ordinary' then
            campaign.drainage_calendar = timer.seed()
            if not campaign.drainage_calendar then return 'save_failed' end
        end
        if not saveCampaign(account, campaign, raw, player) then return 'save_failed' end
        if timer and campaign.drainage_calendar then timer.attach(player, account, campaign.drainage_calendar) end
    end
    return outcome
end

-- The forecast can advance its own field only on the same active record.
-- Re-read persisted state before writing so a stale session cannot overwrite a settlement.
function Story.storeDrainageCalendar(account, expected, value)
    local calendar = GSA.drainage_calendar
    if not calendar or not calendar.valid(expected) or not calendar.valid(value)
        or value.version ~= expected.version
        or value.accepted_game_seconds ~= expected.accepted_game_seconds
        or value.elapsed.minute_ms ~= expected.elapsed.minute_ms
        or value.elapsed.real_online_ms < expected.elapsed.real_online_ms then return false end
    if expected.version == 2 then
        local delta = value.elapsed.real_online_ms - expected.elapsed.real_online_ms
        local sampled = calendar.sample(expected, 0, delta)
        if not sampled or sampled.rain_started_online_ms ~= value.rain_started_online_ms then return false end
    end
    local current, raw = readCampaign(account, 'HIST-02', 'ordinary')
    if not current or current.state ~= 'active' or current.variant ~= 'ordinary'
        or not calendar.valid(current.drainage_calendar)
        or J.encode(current.drainage_calendar) ~= J.encode(expected) then return false end
    current.drainage_calendar = value
    return saveCampaign(account, current, raw)
end


function Story.deliver(player, contract, report, evidence)
    -- A live Office report belongs to its exact protected field/account snapshot.
    if evidence and getPlayerAccount(player) ~= evidence.account then return 'save_failed' end
    local product = products[contract]
    local campaign, account, reason, _, raw = Story.load(player, product and product.mission or 'HIST-01')
    if not campaign then return reason end
    if not currentEvidence(player, account, evidence) then return 'save_failed' end
    local evaluate = product and product.evaluate or Q.evaluate
    local qc = evaluate(report)
    local outcome = P.deliver(campaign, contract, qc.status == 'approved')
    if outcome == 'qc_failed' then return outcome, qc end
    if outcome == 'settled' and not saveCampaign(account, campaign, raw, player, evidence) then
        return 'save_failed'
    end
    return outcome
end

local messages = {
    started = 'Accepted HIST-01: Commerce Street Facades.',
    already_started = 'HIST-01 is already active.',
    already_settled = 'HIST-01 has already been delivered.',
    login_required = 'Log in to save campaign progress.',
    invalid_save = 'Campaign save could not be loaded.',
    paid_city_hall_active = 'Finish or cancel your active paid City Hall job before starting a story contract. Use /gsacitydrain status.',
    paid_university_active = 'Finish, claim or cancel your active paid University commission before starting a story contract. Use /gsauniversity offers.',
    invalid_paid_city_hall = 'Could not verify your paid City Hall job. No story contract was started. Use /gsacitydrain status.',
    invalid_paid_university = 'Could not verify your paid University work. No story contract was started. Use /gsauniversity offers.',
    mission_locked = 'Deliver HIST-01 to unlock HIST-02: Lost storm drains.',
    invalid_variant = 'Usage: /gsastorystart [ordinary|calm]',
    save_failed = 'Campaign save failed. Retry accepting HIST-01.'
}

local function tell(player, message)
    outputChatBox('[GSA Story] ' .. message, player, 180, 230, 255)
end


-- Original recording-manifest templates. Preview is not live campaign evidence.
local response_voices={
    failure={en={speaker="Inspector Bia",line="QC audit rejected the %s batch; check RMSE, coverage, or privacy redaction before resubmitting."},pt={speaker="Inspetora Bia",line="Auditoria do CQ reprovou o lote de %s; verifique RMSE, cobertura ou privacidade antes do reenvio."}},
    rework={en={speaker="Engineer Arnaldo",line="Rework %s: keep prior custody intact and recapture only the gapped segments."},pt={speaker="Engenheiro Arnaldo",line="Retrabalho %s: preserve o lote anterior e capture somente os trechos com lacuna."}},
    calm_intro={en={speaker="Dona Clara",line="Calm Route for %s: municipality-protected corridor with identical payout and QC goals."},pt={speaker="Dona Clara",line="Rota Calma de %s: corredor protegido pela prefeitura com o mesmo pagamento e metas de CQ."}},
}
local function originalResponse(mission,kind,lang)
    if type(mission)~='string' or not mission:match('^HIST%-%d%d$') then return end
    local n=tonumber(mission:sub(-2))
    if n<1 or n>11 then return end
    local cue=response_voices[kind]
    local copy=cue and cue[lang or 'en']
    if copy then return copy.speaker..': '..copy.line:format(mission) end
end
function Story.tellOriginalResponse(player,mission,kind,lang)
    if not isElement(player) or getElementType(player)~='player' then return false end
    local line=originalResponse(mission,kind,lang)
    if not line then return false end
    tell(player,line)
    return true
end
-- Original chapter recording durations are preview metadata, never a wait or award.
local chapter_seconds={30,35,35,45,50,50,55,60,65,70,90}
local function chapterPreview(mission,lang)
    if type(mission)~='string' or not mission:match('^HIST%-%d%d$') then return end
    local duration=chapter_seconds[tonumber(mission:sub(-2))]
    if not duration or (lang and lang~='en' and lang~='pt') then return end
    if lang=='pt' then
        return ('Narrador: Cena do capítulo %s: transição técnica e liberação de equipamentos e setores.'):format(mission),duration
    end
    return ('Narrator: Chapter %s cutscene: technical transition unlocking approved equipment and districts.'):format(mission),duration
end
addCommandHandler('gsastorycue',function(player,_,mission,kind,lang,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local mid=mission and mission:upper()
    if not extra and kind=='cutscene' then
        local chapter,duration=chapterPreview(mid,lang)
        if chapter then
            tell(player,lang=='pt' and 'Prévia de gravação original; não é o estado atual da missão.' or
                'Original recording preview; not the current mission state.')
            tell(player,chapter)
            tell(player,(lang=='pt' and 'Duração original: %d s; pulável, sem espera ou recompensa nesta prévia.' or
                'Original fallback: %d s; skippable, no wait or award in this preview.'):format(duration))
            return
        end
    end
    local line=not extra and originalResponse(mid,kind,lang)
    if not line then return tell(player,'Use /gsastorycue HIST-01..HIST-11 failure|rework|calm_intro|cutscene [en|pt].') end
    tell(player,lang=='pt' and 'Prévia de gravação original; não é o estado atual da missão.' or
        'Original recording preview; not the current mission state.')
    tell(player,line)
end)

function Story.tellActOneUnlocks(player)
    tell(player, 'Campaign unlocks recorded: car purchase, Port and Waterfront. Check purchase eligibility with /gsastoryshop. Travel to those sectors is not playable in this build. Briefing: /gsastory hist-05.')
end

local function loadSurvey(account)
    local raw = getAccountData(account, survey_key)
    if not raw then return nil, 'Set up the survey with /gsastorysite at the west end of a clear area.' end
    local ok, survey = pcall(function() return A.restore(J.decode(raw)) end)
    if not ok then return nil, 'Survey save could not be loaded.' end
    return survey, nil, raw
end

local function activeAccount(player)
    local campaign, account, reason = loadCampaign(player, 'ordinary')
    if not campaign then
        if reason ~= 'player_required' then tell(player, messages[reason]) end
        return
    end
    if campaign.state ~= 'active' then
        tell(player, campaign.state == 'completed' and messages.already_settled or 'Accept HIST-01 with /gsastorystart.')
        return
    end
    return account,campaign
end

local function adviseFacade(player, survey, report)
    if getElementDimension(player) ~= survey.dimension or getElementInterior(player) ~= survey.interior then
        tell(player, 'Return to the interior and dimension where you set up the survey.')
        return true
    end
    if report.next_station then
        local x, y = getElementPosition(player)
        local needed = report.next_needs_photo and 'needs a usable photo' or 'is visible but needs full cell support'
        tell(player, string.format('Synthetic %s %s: east offset %.1f m, north offset %.1f m. Use /gsastorycapture on foot.',
            report.next_feature_id, needed, report.next_station[1] - x, report.next_station[2] - y))
        return true
    end
end

local function digest(bytes)
    local value = hash('sha256', bytes)
    return type(value) == 'string' and value:lower() or nil
end

local function atUploadPoint(player, survey)
    if isPedDead(player) or getPedOccupiedVehicle(player)
        or getElementDimension(player) ~= survey.dimension or getElementInterior(player) ~= survey.interior then
        return false
    end
    local x, y, z = getElementPosition(player)
    return (x-survey.anchor[1])^2 + (y-survey.anchor[2])^2 <= 2.5^2
        and math.abs(z-survey.anchor[3]) <= 1.5
end

local function showUploadPoint(player, survey)
    if getElementDimension(player) ~= survey.dimension or getElementInterior(player) ~= survey.interior then
        tell(player, 'Return to the interior and dimension where you set up the survey to offload.')
        return
    end
    local x, y, z = getElementPosition(player)
    tell(player, string.format('Upload point (site anchor): east %.1f m, north %.1f m, up %.1f m. Offload on foot: /gsastoryoffload.',
        survey.anchor[1]-x, survey.anchor[2]-y, survey.anchor[3]-z))
end

local function protectedPhotos(player, survey)
    local field, reason = Custody.open(survey, survey.protection, digest)
    if not field then
        if reason == 'offload_first' then
            tell(player, 'Offload the field photos before Office review or delivery.')
            showUploadPoint(player, survey)
        else
            tell(player, 'Protected photos could not be verified. Your field photos are kept.')
        end
    end
    return field
end

local function showSurvey(player, survey)
    local report = A.inspect(survey)
    tell(player, string.format('Synthetic facades %d/%d, full support cells %d/%d, usable images %d/%d.',
        #report.feature_ids, #Q.facade_ids, report.covered_cells, #Q.facade_ids, report.valid_images, report.images))
    local protected = survey.protection and Custody.open(survey, survey.protection, digest)
    if survey.protection and not protected then
        tell(player, 'Protected photos could not be verified. Your field photos are kept.')
        return
    end
    local count = protected and #protected.exposures or 0
    tell(player, string.format('Protected photos %d; pending field photos %d.', count, #survey.exposures-count))
    if not adviseFacade(player, survey, report) then
        if count < #survey.exposures then
            showUploadPoint(player, survey)
        elseif count > 0 then
            tell(player, 'Review the protected images with /gsastoryredact, then submit them with /gsastorydeliver.')
        end
    end
end

-- Compare the current virtual four-column framing union without granting
-- coverage, protected custody or Office credit. No write or account mutation.
addCommandHandler('gsastoryframing', function(player, _, ...)
    local account = activeAccount(player)
    if not account then return end
    local n, mode = select('#', ...), ...
    if n>1 or (n==1 and mode~='next' and mode~='protected' and mode~='readiness') then
        tell(player, 'Use /gsastoryframing without arguments, next, protected or readiness.')
        return
    end
    local survey, reason, raw = loadSurvey(account)
    if not survey then
        if getPlayerAccount(player)==account then tell(player,reason) end
        return
    end
    local framing = A.inspect_framing(survey)
    local protected, protected_framing, readiness
    if (mode=='protected' or mode=='readiness') and survey.protection then
        protected=Custody.open(survey,survey.protection,digest)
        if protected then
            protected_framing=A.inspect_framing(protected)
            if mode=='readiness' then readiness=A.inspect(protected) end
        end
    end
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=raw
        or getPlayerAccount(player)~=account then return end
    if mode=='readiness' then
        if not protected then
            tell(player, survey.protection and 'Protected photos could not be verified. Framing practice not evaluated.' or 'Offload first. Framing practice not evaluated.')
            return
        end
        local report=readiness
        local cells=protected_framing.covered_cells
        -- Independent original thresholds applied only to the modeled
        -- protected prefix. This is not the live legacy delivery report.
        tell(player, ('Modeled readiness: area %d/80 (90%%: %s); targets %d/20 (%s); usable photos %d/%d (80%%: %s). Not Office acceptance; privacy and format not assessed.')
            :format(cells,cells>=72 and 'met' or 'gap',#report.feature_ids,#report.feature_ids==20 and 'met' or 'gap',
                report.valid_images,report.images,report.valid_images*5>=report.images*4 and 'met' or 'gap'))
        return
    end
    if mode=='protected' then
        if survey.protection and not protected then
            tell(player, 'Protected photos could not be verified. No protected framing result; field photos are kept.')
            return
        end
        local cells=protected_framing and protected_framing.covered_cells or 0
        local count=protected and #protected.exposures or 0
        tell(player, ('Virtual framing: field %d/80; verified protected %d/80 cells; %d pending-only cells. Photos: %d protected, %d pending. Not Office evidence or mission acceptance.')
            :format(framing.covered_cells,cells,framing.covered_cells-cells,count,#survey.exposures-count))
        return
    end
    if mode=='next' then
        if framing.first_incomplete then
            tell(player, ('Virtual framing: %s missing west-to-east columns %s (1–4). Recenter and stop for a modeled retake. Not Office evidence.')
                :format(framing.first_incomplete,table.concat(framing.missing_columns,', ')))
        else
            tell(player, 'All 80 virtual framing cells are represented. Not Office coverage or mission acceptance.')
        end
        return
    end
    tell(player, ('Virtual framing: %d/%d distinct 2 m cells (%d/%d m²). Includes pending and protected field exposures; not Office coverage or mission acceptance.')
        :format(framing.covered_cells,framing.total_cells,framing.covered_area_m2,framing.total_area_m2))
end)

-- A prospective span is a read-only planning hint, not a site placement,
-- terrain/obstruction check, or exposure. Unknown intents fail closed.
function Story.siteIntent(player,cmd,mission,intent,locale,extra,account,site_key,loader)
    if intent=='preview' and not extra then
        local lang=locale and locale:lower() or 'en'
        local modules={['HIST-01']=GSA.story_survey,['HIST-02']=GSA.drainage,
            ['HIST-03']=GSA.sidewalk,['HIST-04']=GSA.signs}
        local span=modules[mission] and modules[mission].public_site_span()
        if span and (lang=='en' or lang=='pt') then
            if lang=='pt' then
                tell(player,('Prévia de %s: %d vistas públicas; offsets Leste %g a %g m, Norte %g a %g m, a partir da origem proposta.'):format(
                    mission,span.count,span.east_min,span.east_max,span.north_min,span.north_max))
                tell(player,'Não verifica terreno ou obstáculos. Nenhum local, foto ou dado salvo foi alterado.')
            else
                tell(player,('Preview %s: %d public views; east offsets %g to %g m, north %g to %g m from the proposed anchor.'):format(
                    mission,span.count,span.east_min,span.east_max,span.north_min,span.north_max))
                tell(player,'No terrain or obstruction check. No site, exposure or save was changed.')
            end
            return false
        end
    elseif intent=='status' and not extra then
        local lang=locale and locale:lower() or 'en'
        if lang=='en' or lang=='pt' then
            local pt=lang=='pt'
            local raw=getAccountData(account,site_key)
            local survey,_,loaded=loader()
            if getPlayerAccount(player)~=account or getAccountData(account,site_key)~=raw
                or (survey and raw~=loaded) then
                tell(player,pt and 'Estado do local não verificado; tente novamente.' or 'Site state not verified; try again.')
            elseif not raw then
                tell(player,pt and 'Nenhum local salvo; use preview antes de definir.' or 'No saved site; use preview before setup.')
            elseif not survey then
                tell(player,pt and 'Local salvo não pôde ser verificado; nada foi alterado.' or 'Saved site could not be verified; nothing was changed.')
            elseif getElementDimension(player)~=survey.dimension or getElementInterior(player)~=survey.interior then
                tell(player,pt and 'Local salvo em outra dimensão ou interior. Nenhum offset calculado.' or 'Saved site is in another dimension or interior. No offset calculated.')
            else
                local x,y,z=getElementPosition(player)
                local function finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
                if not (finite(x) and finite(y) and finite(z)) then
                    tell(player,pt and 'Posição atual indisponível.' or 'Current position unavailable.')
                else
                    local e,n,u=survey.anchor[1]-x,survey.anchor[2]-y,survey.anchor[3]-z
                    local distance=math.sqrt(e*e+n*n)
                    if not (finite(e) and finite(n) and finite(u) and finite(distance)) then
                        tell(player,pt and 'Posição atual indisponível.' or 'Current position unavailable.')
                    elseif pt then
                        tell(player,('Origem salva de %s: Leste %.1f m, Norte %.1f m, vertical %.1f m; distância horizontal %.1f m.'):format(mission,e,n,u,distance))
                    else
                        tell(player,('Saved %s anchor: east %.1f m, north %.1f m, up %.1f m; horizontal distance %.1f m.'):format(mission,e,n,u,distance))
                    end
                end
            end
            return false
        end
    elseif not locale and not extra and (intent==nil or intent=='relocate') then
        return true
    end
    tell(player,'Usage / Uso: /'..cmd..' [preview [en|pt] | status [en|pt] | relocate]')
    return false
end

addCommandHandler('gsastorysite', function(player, _, intent, locale, extra)
    local account,campaign = activeAccount(player)
    if not account then return end
    if not Story.siteIntent(player,'gsastorysite','HIST-01',intent,locale,extra,account,survey_key,function() return loadSurvey(account) end) then return end
    local expected=getAccountData(account,survey_key)
    if expected and intent ~= 'relocate' then
        tell(player, 'Site already set. Use /gsastorysite relocate to move it here and discard exposures and their protection.')
        return
    end
    if isPedDead(player) or getPedOccupiedVehicle(player) then
        tell(player, 'Set up the survey on foot.')
        return
    end
    local survey = A.new({getElementPosition(player)}, getElementDimension(player), getElementInterior(player))
    if GSA.story_spotter then
        local old=expected and loadSurvey(account)
        GSA.story_spotter.configure_site(survey,campaign.variant,old)
    end
    -- A new site or explicit relocation must commit against exactly
    -- the field state read before acquiring the replacement position.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account or setAccountData(account,survey_key,bytes)~=true
        or getAccountData(account,survey_key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Site save not verified. Check status before retrying.'); return
    end
    tell(player, 'Synthetic Commerce Street is set up. Capture here, then move east 10 m between stations.')
    showSurvey(player, survey)
    if survey.spotter_challenge and GSA.story_spotter then
        if GSA.story_spotter.resume(player) then
            tell(player,'Ordinary route: two fictional spotter sites are marked in orange. /gsastoryspotters status or clean.')
        else
            tell(player,'Spotter route not verified; retry /gsastoryspotters status.')
        end
    end
end)

local capture_messages = {
    outside_route = 'Return to the survey route along the starting east-west line.',
    capture_limit = 'Image limit reached. Use /gsastoryreset confirm to clear exposures and their protection and keep the site.',
    frame_unavailable = 'Camera position or motion unavailable.',
    motion_blur = 'Image blurred. Stop or slow down and retry.',
    lens_obstruction = 'Lens obstruction exceeds 20%. Stop and use /gsastoryspotters clean, then retake.'
}

addCommandHandler('gsastorycapture', function(player)
    local account = activeAccount(player)
    if not account then return end
    local survey, reason, expected = loadSurvey(account)
    if not survey then tell(player, reason); return end
    if getElementDimension(player) ~= survey.dimension or getElementInterior(player) ~= survey.interior then
        tell(player, 'Return to the survey interior and dimension.')
        return
    end
    if isPedDead(player) or getPedOccupiedVehicle(player) then
        tell(player, 'Use the story camera on foot.')
        return
    end
    local vx, vy, vz = getElementVelocity(player)
    if type(vx) ~= 'number' or type(vy) ~= 'number' or type(vz) ~= 'number' then
        tell(player, capture_messages.frame_unavailable)
        return
    end
    local obstruction
    local position={getElementPosition(player)}
    if survey.spotter_challenge then
        obstruction=GSA.story_spotter and GSA.story_spotter.capture_obstruction(player,account,survey,expected)
        if obstruction==nil then tell(player,'Spotter state not verified. Retry /gsastoryspotters status.');return end
    end
    local image, rejected = A.capture(survey, position, {vx * 50, vy * 50, vz * 50},obstruction)
    if not image then tell(player, capture_messages[rejected]); return end
    -- Only report a recorded exposure when the same account can read
    -- exactly the new bytes derived from its still-current field snapshot.
    local bytes=J.encode(survey)
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account or not setAccountData(account,survey_key,bytes)
        or getAccountData(account,survey_key)~=bytes or getPlayerAccount(player)~=account then
        tell(player, 'Survey save failed. Retry the exposure.')
        return
    end
    if image.pixel then
        local result = image.cell_pixels and ' photographed with full cell coverage.'
            or ' visible. Reposition to cover its entire cell.'
        local demo = string.format(' Framing demo: %d/4 virtual columns; not survey coverage.', image.framing_demo_columns)
        if image.framing_demo_columns < 4 then demo = demo .. ' Recenter at this station and stop.' end
        tell(player, image.feature_id .. result .. demo)
    else
        tell(player, capture_messages[image.reason] or 'Image rejected. Reposition and retry.')
    end
end)

addCommandHandler('gsastoryreset', function(player, _, confirmation)
    local account = activeAccount(player)
    if not account then return end
    if confirmation ~= 'confirm' then
        tell(player, 'Use /gsastoryreset confirm to clear exposures and their protection and keep the site.')
        return
    end
    local survey, reason, expected = loadSurvey(account)
    if not survey then tell(player, reason); return end
    if #survey.exposures == 0 then tell(player, 'No exposures to clear.'); return end
    survey.exposures = {}
    survey.redacted_through = nil
    survey.protection = nil
    -- A destructive reset must not discard a newer field snapshot or
    -- report success when read-back cannot verify the same account.
    local bytes=J.encode(survey)
    local saved=getPlayerAccount(player)==account and getAccountData(account,survey_key)==expected
        and getPlayerAccount(player)==account and setAccountData(account,survey_key,bytes)==true
        and getAccountData(account,survey_key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Exposures cleared. Survey site kept.' or 'Reset not verified. Check status before retrying.')
end)

-- The setup anchor is the portable synthetic upload point, not a field
-- camera station substitute. A privacy recipe cannot create raw custody.
addCommandHandler('gsastoryoffload', function(player)
    local account = activeAccount(player)
    if not account then return end
    local survey, reason, expected = loadSurvey(account)
    if not survey then tell(player, reason); return end
    if not atUploadPoint(player, survey) then showUploadPoint(player, survey); return end
    local receipt, problem = Custody.seal(survey, digest)
    if not receipt then
        tell(player, problem == 'no_field_evidence' and 'Capture images before offloading.' or
            'Offload could not be verified. Your field photos are kept.')
        return
    end
    -- A receipt or an already-protected response must refer to the same
    -- currently logged-in account and exact field bytes, after the read.
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account then
        tell(player,'Offload save not verified. Check status before retrying.'); return
    end
    if survey.protection and survey.protection.bytes == receipt.bytes and survey.protection.digest == receipt.digest then
        tell(player, 'Current field photos already protected.')
        return
    end
    survey.protection = receipt
    local bytes = J.encode(survey)
    if setAccountData(account,survey_key,bytes)~=true or getAccountData(account,survey_key)~=bytes
        or getPlayerAccount(player)~=account then
        tell(player, 'Offload save not verified. Check status before retrying.')
        return
    end
    tell(player, string.format('Protected %d photos. Offload does not approve delivery.', #survey.exposures))
end)

addCommandHandler('gsastoryredact', function(player)
    local account = activeAccount(player)
    if not account then return end
    local survey, reason, expected = loadSurvey(account)
    if not survey then tell(player, reason); return end
    local protected = protectedPhotos(player, survey)
    if not protected then return end
    local unverified='Privacy review save failed. Check status before retrying.'
    -- Even an already-reviewed receipt must describe the same current
    -- account and exact field bytes, including after the expected read.
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=expected
        or getPlayerAccount(player)~=account then tell(player,unverified); return end
    local count = #protected.exposures
    if (survey.redacted_through or 0) >= count then tell(player, 'Current protected exposures already reviewed.'); return end
    survey.redacted_through = count
    local bytes = J.encode(survey)
    -- The recipe may only update the exact verified field/protected receipt.
    -- A successful API return without matching committed bytes is not approval.
    local saved = setAccountData(account,survey_key,bytes)==true
        and getAccountData(account,survey_key)==bytes and getPlayerAccount(player)==account
    tell(player, saved and 'Privacy mask applied to the protected synthetic thumbnails.' or unverified)
end)

local delivery_messages = {
    format_invalid = 'No valid image bundle. Collect usable photographs.',
    privacy_not_redacted = 'Some thumbnails are unmasked. Use /gsastoryredact and retry.',
    coverage_limit = 'Cover at least 90% of the synthetic survey cells.',
    image_quality = 'At least 80% of images must be usable. Recollect from the marked route at lower speed.'
}

addCommandHandler('gsastoryreview', function(player, _, ...)
    local account=activeAccount(player)
    if not account then return end
    local n,mode=select('#',...),...
    if n>1 or (n==1 and mode~='all' and mode~='prune-rejected') then
        tell(player,'Use /gsastoryreview all or /gsastoryreview prune-rejected.')
        return
    end
    local survey,reason,raw=loadSurvey(account)
    if not survey then
        if getPlayerAccount(player)==account then tell(player,reason) end
        return
    end
    local result,why=Custody.review(survey,survey.protection,digest,mode=='prune-rejected')
    if getPlayerAccount(player)~=account or getAccountData(account,survey_key)~=raw
        or getPlayerAccount(player)~=account then return end
    if not result then
        tell(player,why=='offload_first' and 'Offload first. No protected photos reviewed.' or 'Protected photos could not be verified. No review.')
        return
    end
    tell(player,('Modeled Office selection: %d/%d usable photos; %d protected, %d pruned, %d pending. No delivery or reward.'):format(
        result.report.valid_images,result.report.images,result.protected_count,result.pruned_count,result.pending_count))
end)

addCommandHandler('gsastorydeliver', function(player, _, ...)
    local n,mode=select('#',...),...
    local prune=n==1 and mode=='prune-rejected'
    local account = activeAccount(player)
    if not account then return end
    local survey, reason, expected = loadSurvey(account)
    if not survey then tell(player, reason); return end
    local protected = protectedPhotos(player, survey)
    if not protected then return end
    -- Like the original Office, evaluate the protected selection even when
    -- an unused field buffer remains. Pending photos never enter QC.
    local result = Custody.review(survey, survey.protection, digest, prune)
    if not result then
        tell(player, 'Protected photos could not be verified. Your field photos are kept.')
        return
    end
    local report = result.report
    local outcome, qc = Story.deliver(player, B.contract_id, report,
        {account=account,key=survey_key,raw=expected})
    if outcome == 'qc_failed' and getElementDimension(player) == survey.dimension
        and getElementInterior(player) == survey.interior then
        Story.tellOriginalResponse(player, 'HIST-01', 'failure')
    end
    if outcome == 'settled' then
        tell(player, 'Delivered HIST-01. Use /gsastory for the reward and successor unlock.')
    elseif outcome == 'save_failed' then
        tell(player, 'Delivery save failed. Your survey is kept. Retry delivery.')
    elseif qc and qc.reason == 'missing_features' then
        tell(player, 'Missing facades: ' .. table.concat(qc.missing, ', ') .. '.')
        if result.pending_count > 0 then
            tell(player, string.format('%d field photos still pending offload.', result.pending_count))
            showUploadPoint(player, survey)
        else
            adviseFacade(player, survey, report)
        end
    elseif qc then
        tell(player, delivery_messages[qc.reason] or 'Image bundle failed quality checks.')
        if result.pending_count > 0 then
            tell(player, string.format('%d field photos still pending offload.', result.pending_count))
            showUploadPoint(player, survey)
        elseif qc.reason == 'coverage_limit' then
            adviseFacade(player, survey, report)
        end
    else
        tell(player, messages[outcome] or 'HIST-01 could not be delivered.')
    end
end)

local drainage_messages = {
    started = 'Accepted HIST-02: Lost storm drains.',
    already_started = 'HIST-02 is already active.',
    already_settled = 'HIST-02 has already been delivered.',
    save_failed = 'Campaign save failed. Retry accepting HIST-02.',
    invalid_variant = 'Usage: /gsastorystart hist-02 [ordinary|calm]'
}

local sidewalk_messages = {
    started = 'Accepted HIST-03: Accessible sidewalk. /gsastory hist-03',
    mission_locked = 'Deliver HIST-02 to unlock Accessible sidewalk.',
    bicycle_required = 'Buy the campaign bicycle before accepting HIST-03. /gsastoryshop',
    invalid_receipt = 'The bicycle purchase receipt could not be loaded.',
    already_started = 'HIST-03 is already active.',
    already_settled = 'HIST-03 has already been delivered.',
    save_failed = 'Campaign save failed. Retry accepting HIST-03.',
    invalid_variant = 'Usage: /gsastorystart hist-03 [ordinary|calm]'
}

local signs_messages = {
    started = 'Accepted HIST-04: Avenue Traffic Signs. /gsastory hist-04',
    mission_locked = 'Deliver HIST-03 to unlock Avenue Traffic Signs.',
    scooter_required = 'Buy the campaign scooter before accepting HIST-04. /gsastoryshop',
    invalid_receipt = 'A campaign purchase receipt could not be loaded.',
    already_started = 'HIST-04 is already active.',
    already_settled = 'HIST-04 has already been delivered.',
    save_failed = 'Campaign save failed. Retry accepting HIST-04.',
    invalid_variant = 'Usage: /gsastorystart hist-04 [ordinary|calm]'
}

-- Campaign premise from original specs/visao.md, shared gameplay.md; not quoted dialogue.
local campaign_intro = 'In São Datum, Elias Anacleto, an unemployed cartographic engineering graduate, inherits a handcart and the hen Gimbalina from his grandmother. His surveys challenge land grabbing and clandestine construction sustained by outdated maps.'
-- Original product vision (d1391d81) and shared gameplay (beb096d0).
-- Backstory, not a starting ledger adjustment or a mission acceptance.
local campaign_intro_lines = {
    en = {
        'Elias Anacleto recently graduated in cartographic engineering. Unemployed and penniless, he inherits a handcart and the hen Gimbalina from his grandmother.',
        'In São Datum, outdated maps sustain land grabbing, clandestine construction and bureaucracy. Elias starts mobile mapping with the handcart and aims for an MMS van.',
        'He drives, plans, calibrates and negotiates instead of fighting. Contracts produce survey data approved by quality control; Coords are the in-world currency.',
        'Original campaign premise. Reading does not start a contract, assign a vehicle or change your balance.'
    },
    pt = {
        'Elias Anacleto é recém-formado em Engenharia Cartográfica. Sem emprego e sem dinheiro, herda da avó um carrinho de mão e a galinha Gimbalina.',
        'Em São Datum, mapas desatualizados sustentam grilagem, obras clandestinas e burocracia. Elias começa o levantamento móvel com o carrinho e quer chegar à van MMS.',
        'Ele dirige, planeja, calibra e negocia em vez de combater. Os contratos resultam em dados aprovados pelo controle de qualidade; Coords são a moeda do jogo.',
        'Premissa original da campanha. A leitura não inicia contrato, entrega veículo nem altera o saldo.'
    }
}
-- Adapt the Office greeting/proposal; the control/check guidance remains an unattributed survey tip.
local facade_brief = [[Dona Clara (Office): "Coffee's ready, Elias. City Hall's contract is posted: survey the Commerce Street facades."]] ..
    ' Survey tip: Use control points to fit the survey and separate checkpoints to verify it.'

local followups = {
    ['HIST-02'] = {messages = drainage_messages, title = 'Lost storm drains', show = 'showDrainage',
        vehicle = 'bicycle', next_command = '/gsastoryshop',
        brief = 'City Hall needs an inventory of storm drains. In ordinary mode, if rain blurs a view, use /gsadrainexposure short and retake it. Calm mode stays dry.'},
    ['HIST-03'] = {messages = sidewalk_messages, title = 'Accessible sidewalk', show = 'showSidewalk',
        vehicle = 'scooter', next_command = '/gsastoryshop',
        brief = 'The university needs an accessibility survey: record curb heights and clear sidewalk widths, then verify them with independent checkpoints.'},
    ['HIST-04'] = {messages = signs_messages, title = 'Avenue Traffic Signs', show = 'showSigns',
        brief = 'Arnaldo: City Hall commissioned a scooter survey of 12 signs on Commerce Avenue (Avenida do Comércio). On the synthetic route, take two separated views per sign. If glare hides one view, retake it from an oblique angle on the same side.'}
}

-- The original localized title and summary are only a preview, not a
-- supported-mission definition or a career transition.
local bus_original_brief = {
    en = {
        title = 'Bus Corridor 360°',
        summary = 'Map the Waterfront & Port transit corridor (360° off-peak window 10:00–16:00) to unlock the Kombi.',
        notice = 'Original briefing only. Capture opens at 10:00 and closes at 16:00. Not playable in MTA yet; reading does not unlock anything.',
    },
    pt = {
        title = 'Corredor de Ônibus 360°',
        summary = 'Mapeie o corredor da Orla e Porto em 360° fora do pico (10h–16h) para liberar a Kombi.',
        notice = 'Apenas briefing original. A captura abre às 10h e fecha às 16h. A missão ainda não é jogável no MTA; a leitura não libera nada.',
    },
}

local unavailable_chapters = {
    ['HIST-05'] = {title = bus_original_brief.en.title, brief = {
        'Mestre Bastos: Original City Hall assignment: survey six blue bus-stop signs along the marked lanes in the Port and Waterfront. Use a car with panoramic cameras.',
        'Dona Clara: Initialize navigation before collecting images. Survey between 10:00 and before 16:00; check the clock with /gsasurveywindow.',
        'Arnaldo: Collect six-face panoramas from separated positions, then offload the observations for Office review.',
        'Inspector Bia: The intermediate Office inventory needs all six stops, 90% usable stop photos, 6 m RMSE or better, privacy redaction and valid format.',
        'Mestre Bastos: Original approval opens Kombi purchase at 20 City Hall reputation. This briefing is not a playable route or the full corridor delivery.'
    }},
    ['HIST-06'] = {title = 'The Harbor Tunnel', brief = {
        'The University commissions the survey. Dona Clara leads the proposal, preparation and delivery; Arnaldo handles the discovery, and Inspector Bia the correction.',
        'Original assignment: scan the 200 m Port tunnel with Kombi LiDAR. There are no GNSS fixes under the roof.',
        'Record a zero-velocity update at each portal. Use protected LiDAR with calibrated mounting and recorded range observations.',
        'Original delivery calls for 90% of useful 2 m grid cells at 5 returns/m² or more, and mean density at least 5 returns/m².',
        'Each of three independent check plates must have vertical RMSE at most 0.20 m. Adjacent plate height-difference RMSE must be at most 0.10 m.',
        'Original field guide: start at the west orange platform, then follow the marked lane at about 3 m/s. Stop on both orange portal platforms.',
        'Offload at either portal or the blue midpoint platform. Midpoint offload protects the scan; it does not count as a portal stop or approve the delivery.'
    }},
    ['HIST-07'] = {title = 'Viaduct Inspection', brief = {
        'Survey 100 m below the Port viaduct deck. The original job requires a Kombi or a higher compatible platform.',
        'The University commissions the survey. Arnaldo leads the proposal and delivery. See /gsastory hist-07 commissioner [en|pt].',
        'Keep underside cloud check panels separate from the published height-form controls V01–V03. Report ellipsoidal h and orthometric H in separate fields.',
        'Calculate H = h - N_g using the supplied fictional geoid separation, not the northing. Each height has its own 0.02 m tolerance, even in Calm City.',
        'An accepted cloud with incorrect heights needs only a form correction against the same protected upload. A valid form cannot approve an incomplete cloud.',
        'For field offload at either viaduct pad, get within 8 m in 3D. Pending LiDAR does not count in the Office. Successful offload protects the scan; it does not mean approval.',
        'Only approved Office delivery unlocks Serra and pickup purchase eligibility in the original story. The pickup still requires 40 global reputation to buy.',
        'Try /gsaviaductpractice office to correct the form, or /gsaheightpractice for one control. Neither starts the mission.'
    }},
    ['HIST-08'] = {title = 'Night of Rain', brief = {
        'City Hall needs a roadway point cloud. Inspector Bia leads the assignment. The original survey starts at 21:00 in rain and requires a pickup.',
        'Calm City removes hostile interruptions, not the rain, the effect on the observations, or the required survey product.',
        'Offload in the field. In the Office, apply the rain filter to the protected observations. It uses intensity and support from nearby returns, not hidden weather labels.',
        'If the filter is the only missing step, reprocess the same upload. If sections still have gaps, recollect them and upload again. Try the separate /gsarainpractice drill.'
    }},
    ['HIST-09'] = {title = 'Grilleiros in the Rearview', subtitle = 'Serra Boundary Survey', brief = {
        'City Hall commissions Elias to survey six suspected moved boundary marks. Mestre Bastos leads the briefing.',
        'Compare the field readings with the historical cadastre and report discrepancies. Do not overwrite the recorded marks.',
        'In the original, stop at both orange stations A and B for each mark, then upload at a blue pad. The upload protects the readings; it is not Office approval.',
        'Calm City removes the pursuit but keeps the same readings, rewards and campaign progression.',
        'The original Act 2 closes at approved Office delivery, not in the field. Try the separate /gsaserrapractice drill.'
    }},
    ['HIST-10'] = {title = 'Ghost Construction', brief = {
        'City Hall commissions Elias to map the Port worksite perimeter with Kombi LiDAR. Dona Clara leads the briefing.',
        'The original route covers four sides of the site. Stop at a red point and complete a calibrated field upload before Office review.',
        'Calm City removes the Cement Cartel pursuit during the upload, not the upload or survey checks.',
        'Only Office approval opens van purchase and clears the finale prerequisite. Original shop: 60 global reputation and 60,000 Coords base price. See /gsaworkspractice.'
    }},
    ['HIST-11'] = {title = 'The Great Survey', brief = {
        'City Hall asks Elias to survey the contracted roads for a citywide pavement profile. Arnaldo leads the proposal and delivery.',
        'Old Center, Port, Waterfront and Serra each need their own protected upload, point-cloud review and pavement-profile review.',
        'Ordinary finale: at least 90% of useful 2 m grid cells must reach 20 distinct returns per m². The entire useful footprint must also average 20 returns per m².',
        'Each of the two independent road patches has its own 0.050 m plane RMSE limit. A good patch cannot replace a failed or missing check.',
        'Upload any pending van returns before requesting review. Only approved Office delivery completes the original campaign. Try /gsafinalepractice handoff pending or handoff cleared.',
        "The original game's optional point-cloud view after completion samples the city scene, not your LiDAR scans or uploads. It is not the survey product."
    }}
}

-- This shows the next available practice step, not campaign eligibility.
local function showBusPracticeHandoff(player)
    local shop = GSA.story_shop
    local offer = shop and shop.inspect(player, 'car')
    if not offer or not offer.eligible then return end
    if offer.owned then
        tell(player, 'Practice only: deploy your owned wagon with /gsastorycar. Stop it on level outdoor ground and use /gsabuslane start.')
    elseif offer.balance < offer.price then
        tell(player, string.format('The current survey car quote is %d Coords. You need %d more. Paid City Hall work: /gsacitydrain offers.',
            offer.price, offer.price - offer.balance))
    else
        tell(player, 'You can afford the survey car. Use /gsastorybuy car to buy it, or /gsastoryshop to review the quote. No purchase was made.')
    end
end

-- Names and the Old Center lessons come from the original Geopedia and
-- landmark catalog. This lists no coordinates, sites or occupancy state.
local landmark_catalog = {
    ['old-center'] = {
        {'Zero Stone of São Datum', 'Marco Zero de São Datum',
            'The origin pillar anchors local control traverses past the sidewalks and facades of Old Center.'},
        {'Old Commerce Clock Bench', 'Referência do Relógio do Comércio',
            'This brass height reference links the early railway leveling to drainage on Commerce Street.'},
    },
    port = {
        {'Customs Wharf Pillar', 'Pilar da Alfândega do Porto'},
        {'Harbor Breakwater Mark', 'Marco do Quebra-Mar Portuário'},
    },
    waterfront = {
        {'Waterfront Tide Gauge Reference', 'Referência do Marégrafo da Orla'},
        {'Promenade Geodetic Obelisk', 'Obelisco Geodésico do Calçadão'},
    },
    serra = {
        {'Serra Triangulation Beacon', 'Farol de Triangulação da Serra'},
        {'Viaduct Control Monolith', 'Monólito de Controle do Viaduto'},
    },
}

addCommandHandler('gsalandmarks', function(player, _, region)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local landmarks = landmark_catalog[region and region:lower()]
    if not landmarks then
        tell(player, 'Optional landmark notes: /gsalandmarks old-center, port, waterfront or serra.')
        return
    end
    tell(player, 'Original São Datum catalog only. No site, reward or survey control is assigned here.')
    for _, landmark in ipairs(landmarks) do
        tell(player, landmark[1] .. ' / ' .. landmark[2])
        if landmark[3] then tell(player, landmark[3]) end
    end
end)

local function answerUnavailableChapter(player, mission, showBrief)
    local chapter = unavailable_chapters[mission]
    if not chapter then return false end
    if isElement(player) and getElementType(player) == 'player' then
        local label = chapter.subtitle and (chapter.title .. ' · ' .. chapter.subtitle) or chapter.title
        tell(player, string.format('%s: %s is not playable in MTA yet.', mission, label))
        if showBrief and chapter.brief then
            for _, line in ipairs(chapter.brief) do tell(player, line) end
            if mission == 'HIST-05' then showBusPracticeHandoff(player) end
        end
    end
    return true
end

addCommandHandler('gsastorystart', function(player, _, argument, variant)
    local mission = argument and argument:upper()
    if answerUnavailableChapter(player, mission, false) then return end
    local followup = followups[mission]
    if followup then
        local outcome = Story.start(player, variant, mission)
        if outcome ~= 'player_required' then tell(player, followup.messages[outcome] or messages[outcome]) end
    else
        local outcome = Story.start(player, argument)
        if outcome ~= 'player_required' then tell(player, messages[outcome]) end
    end
end)

-- Original dialogue only; the matching shared fixture is pinned in the README.
local sidewalk_voices = {
    {en = "Inspector Bia: The university needs curb heights and sidewalk widths along eight segments.",
        pt = "Inspetora Bia: A universidade contratou o levantamento de altura de guia e largura de oito trechos de calçada."},
    {en = "Dona Clara: Deploy on the bicycle with the supplied local control targets and reference planes.",
        pt = "Dona Clara: Saia de bicicleta com os alvos e planos locais de controle fornecidos pelo contrato."},
    {en = "Engineer Arnaldo: Local control planes tighten relative precision between camera passes even with basic GNSS.",
        pt = "Engenheiro Arnaldo: Os planos de controle locais melhoram a precisão relativa entre passadas mesmo com GNSS básico."},
    {en = "Inspector Bia: Keep independent checkpoints untouched until final CQ checks relative accuracy.",
        pt = "Inspetora Bia: Mantenha os pontos de checagem isolados até a auditoria final do CQ relativa."},
    {en = "Inspector Bia: University CQ passed and unlocked the motor scooter for faster routes.",
        pt = "Inspetora Bia: O CQ da universidade aprovou a entrega e liberou a motoneta para rotas mais rápidas."},
}

local signs_voices = {
    {en = "Engineer Arnaldo: City Hall commissioned a full 12-sign corridor inventory along Commerce Avenue using the motor scooter.",
        pt = "Engenheiro Arnaldo: A Prefeitura encomendou o inventário completo de 12 placas da Avenida do Comércio com a motoneta."},
    {en = "Dona Clara: Roll out on the motor scooter with the initial RGB camera, basic GNSS, and corridor control targets.",
        pt = "Dona Clara: Saia de motoneta com câmera RGB inicial, GNSS básico e os alvos de controle da avenida."},
    {en = "Engineer Arnaldo: Oblique camera angles cut retroreflective sign glare so sign legends stay legible for extraction.",
        pt = "Engenheiro Arnaldo: Ângulos oblíquos reduzem o brilho retrorrefletivo das placas e mantêm o texto legível na captura."},
    {en = "Inspector Bia: Verify every sign segment against blind checkpoints and mask any pedestrian or plate before shipping.",
        pt = "Inspetora Bia: Valide cada placa contra checkpoints cegos e mascare pedestres ou veículos antes da entrega."},
    {en = "Engineer Arnaldo: Act 1 closed cleanly: City Hall approved the survey, unlocking the survey car, Port, and Waterfront districts.",
        pt = "Engenheiro Arnaldo: Ato 1 concluído: a Prefeitura aprovou o lote, liberando o carro de pesquisa e os setores Porto e Orla."},
}

local facade_voices = {
    {en = "Dona Clara: City Hall needs a clean inventory of all 20 Commerce Street facades.",
        pt = "Dona Clara: A prefeitura precisa de um levantamento limpo das 20 fachadas da Rua do Comércio."},
    {en = "Dona Clara: Mount the initial camera and basic GNSS on your handcart—no advanced sensors needed.",
        pt = "Dona Clara: Monte a câmera inicial e o GNSS básico no carrinho — nenhum sensor avançado é necessário."},
    {en = "Engineer Arnaldo: Use control targets to adjust your local trajectory; checkpoints are held back solely for final CQ verification.",
        pt = "Engenheiro Arnaldo: Use os alvos de controle para ajustar o levantamento; os pontos de checagem ficam reservados apenas para a verificação final do CQ."},
    -- The original correction reports two specific findings; keep live QC feedback instead.
    [5] = {en = "Dona Clara: Deliver the approved bundle once to settle payment and unlock Mission HIST-02.",
        pt = "Dona Clara: Entregue o pacote aprovado uma vez para receber o pagamento e desbloquear a missão HIST-02."},
}

local drainage_voices = {
    {en = "Engineer Arnaldo: Locate and photograph 12 blocked storm drains before the afternoon shower rolls in.",
        pt = "Engenheiro Arnaldo: Localize e fotografe 12 bocas de lobo antes que a chuva da tarde piore a visibilidade."},
    {en = "Dona Clara: Rain will challenge shutter speed and lens clarity, not trigger an instant mission failure.",
        pt = "Dona Clara: A chuva anunciada dificulta a exposição e a lente, sem causar falha instantânea fora do prazo."},
    {en = "Engineer Arnaldo: Heavy drops add motion blur and glare—slow down or shorten exposure to preserve usable images.",
        pt = "Engenheiro Arnaldo: Gotas e velocidade aumentam o arrasto — reduza o ritmo ou ajuste a captura para manter imagens válidas."},
    {en = "Inspector Bia: Replace rain-blurred shots inside the office recipe before submitting to CQ.",
        pt = "Inspetora Bia: Substitua as fotos borradas pela chuva na receita do escritório antes de enviar ao CQ."},
    {en = "Engineer Arnaldo: City Hall approved the drainage survey and unlocked bicycle purchases in the shop.",
        pt = "Engenheiro Arnaldo: A prefeitura aprovou o levantamento de drenagem e liberou a bicicleta na loja."},
}

-- The caller presents only an observed Office rain-quality rejection or
-- a saved, approved delivery. Preview always uses the separate first 3 lines.
function Story.tellDrainageOfficeVoice(player, approved, lang)
    local line = drainage_voices[approved and 5 or 4]
    tell(player, line[lang == "pt" and "pt" or "en"])
end

local voice_catalogs = {
    ['HIST-02'] = {
        lines = drainage_voices,
        preview_count = 3,
        title = {en = 'Lost storm drains: original dialogue from the City Hall contract.',
            pt = 'Bueiros Perdidos: falas originais do contrato da Prefeitura.'},
        unlock = {en = 'Delivery unlocks bicycle purchase eligibility, not ownership. /gsastoryshop',
            pt = 'A entrega permite comprar a bicicleta; não concede a posse. /gsastoryshop'}
    },
    ['HIST-01'] = {
        lines = facade_voices,
        preview_count = 3,
        title = {en = 'Commerce Street facades: original dialogue from the City Hall contract.',
            pt = 'Fachadas da Rua do Comércio: falas originais do contrato da Prefeitura.'}
    },
    ['HIST-03'] = {
        lines = sidewalk_voices,
        title = {en = 'Accessible sidewalk: original dialogue from the University contract.',
            pt = 'Calçada acessível: falas originais do contrato da universidade.'},
        unlock = {en = 'Delivery unlocks scooter purchase eligibility. Check ownership or the quote with /gsastoryshop.',
            pt = 'A entrega permite comprar a motoneta. Consulte a posse ou o preço em /gsastoryshop'}
    },
    ['HIST-04'] = {
        lines = signs_voices,
        title = {en = 'Avenue Traffic Signs: original dialogue from the City Hall contract.',
            pt = 'Placas da avenida: falas originais do contrato da Prefeitura.'},
        unlock = {en = 'Delivery unlocks car purchase eligibility, not ownership. Port and Waterfront travel is not playable in this build. /gsastoryshop',
            pt = 'A entrega permite comprar o carro. Ainda não há viagem ao Porto nem à Orla nesta versão. /gsastoryshop'}
    }
}

local function showOriginalVoices(player, language, campaign, mission)
    local lang = language and language:lower() or 'en'
    if lang ~= 'en' and lang ~= 'pt' then
        tell(player, 'Usage: /gsastory ' .. mission:lower() .. ' brief [en|pt]')
        return
    end
    local briefing = voice_catalogs[mission]
    tell(player, briefing.title[lang])
    for index = 1, briefing.preview_count or 4 do tell(player, briefing.lines[index][lang]) end
    if campaign.state == 'completed' then
        tell(player, briefing.lines[5][lang])
        if briefing.unlock then tell(player, briefing.unlock[lang]) end
    end
end

local final_original_brief = {
    en = {
        title = "The Great Survey",
        summary = "Survey arterial corridors across all 4 regions of São Datum using the Engineering MMS Van.",
        notice = "Original briefing only. Reading does not start the finale, grant a van, or complete the campaign.",
    },
    pt = {
        title = "O Grande Levantamento",
        summary = "Cubra os corredores viários nas 4 regiões de São Datum com a Van MMS de Engenharia.",
        notice = "Apenas briefing original. A leitura não inicia a missão, não concede a van nem conclui a campanha.",
    },
}

local works_original_brief = {
    en = {
        title = "Ghost Construction",
        summary = "Map the clandestine perimeter under faction pressure to unlock the Engineering MMS Van.",
        notice = "Original briefing only. Reading does not start the job, unlock the van, or grant ownership.",
    },
    pt = {
        title = "Obra Fantasma",
        summary = "Mapeie o perímetro clandestino para desbloquear a Van MMS de Engenharia.",
        notice = "Apenas briefing original. A leitura não inicia a missão, não desbloqueia a van nem concede o veículo.",
    },
}

local sidewalk_original_brief = {
    en = {
        title = "Accessible sidewalk",
        summary = "Measure 8 sidewalk width and curb segments by bicycle using supplied local control planes; unlocks the scooter.",
        notice = "Original briefing only. Reading does not start the survey, unlock scooter purchase, or grant a scooter.",
    },
    pt = {
        title = "Calçada Acessível",
        summary = "Medir 8 segmentos de largura e degrau de calçada de bicicleta usando planos de controle locais fornecidos; libera a motoneta.",
        notice = "Apenas briefing original. A leitura não inicia o levantamento, não libera a compra da motoneta nem concede o veículo.",
    },
}

local facade_original_summary = {
    en = {
        title = "Commerce Street facades",
        summary = "Capture all 20 commerce street facades with the handcart, offload atomically, apply privacy masks, fix QC rework, and deliver.",
        notice = "Original briefing only. Reading does not start or deliver the survey.",
    },
    pt = {
        title = "Fachadas da Rua do Comércio",
        summary = "Capturar todas as 20 fachadas da Rua do Comércio com o carrinho, descarregar em segurança, aplicar máscaras de privacidade, corrigir no CQ e entregar.",
        notice = "Apenas briefing original. A leitura não inicia nem entrega o levantamento.",
    },
}

local facade_original_steps = {
    en = {
        title = facade_original_summary.en.title,
        steps = {
            "Step 1: Collect field photos around Commerce Street",
            "Step 2: Offload batch and run office recipe",
            "Step 3: Recollect missed facades and apply privacy redaction",
            "Step 4: Deliver approved product and confirm ledger payout",
        },
        notice = "Original tutorial guidance only. Reading does not start a survey, trigger rework, or pay a reward.",
    },
    pt = {
        title = facade_original_summary.pt.title,
        steps = {
            "Passo 1: Coletar fotos em campo pela Rua do Comércio",
            "Passo 2: Descarregar lote e executar receita no escritório",
            "Passo 3: Recoletar fachadas pendentes e aplicar máscara de privacidade",
            "Passo 4: Entregar produto aprovado e confirmar pagamento no livro-caixa",
        },
        notice = "Apenas orientação do tutorial original. A leitura não inicia o levantamento, não aciona retrabalho nem paga recompensa.",
    },
}

-- Original neutral source geometry, not the portable MTA site or a
-- mission acceptance check. The shared witness keeps the pinned source.
local facade_original_geometry = {
    en = {
        title = "Original Commerce tutorial geometry",
        steps = {
            "20 facade panels: 10 m centre spacing; each 8 m wide, 2 m high and 0.2 m deep.",
            "Centre span 190 m; outer edge span 198 m; 160 m total panel width with nineteen 2 m gaps.",
            "Original ENU centres: E 500020 to 500210, N 7400005, U 101 m; authored ground top U 100 m.",
            "48 neutral source objects in Old Center. Do not treat these coordinates as a native MTA route or live survey observations.",
        },
        notice = "Source geometry reference only. Reading does not create a site, accept observations or pay a reward.",
    },
    pt = {
        title = "Geometria original do tutorial da Rua do Comércio",
        steps = {
            "20 painéis de fachada: centros a cada 10 m; 8 m de largura, 2 m de altura e 0,2 m de profundidade.",
            "Distância entre centros extremos: 190 m; extensão externa: 198 m; 160 m de painéis e dezenove vãos de 2 m.",
            "Centros ENU originais: E 500020 a 500210, N 7400005, U 101 m; topo do terreno original U 100 m.",
            "48 objetos neutros no Centro Antigo. Estas coordenadas não representam uma rota nativa do MTA nem observações de campo.",
        },
        notice = "Apenas referência geométrica original. A leitura não cria local, aceita observações nem paga recompensa.",
    },
}
local drainage_original_summary = {
    en = {
        title = "Lost storm drains",
        summary = "Inventory 12 storm drains on the handcart before announced rain degrades image quality; unlocks the bicycle purchase.",
        notice = "Original briefing only. Reading does not start rain, accept the job, or grant a bicycle.",
    },
    pt = {
        title = "Bueiros Perdidos",
        summary = "Inventariar 12 bocas de lobo com o carrinho antes que a chuva anunciada degrade a qualidade das imagens; libera a compra da bicicleta.",
        notice = "Apenas briefing original. A leitura não inicia a chuva, não aceita o trabalho nem concede a bicicleta.",
    },
}
local serra_original_summary = {
    en = {
        title = "Grilleiros in the Rearview",
        subtitle = "Serra Boundary Survey",
        summary = "Detect displaced boundary monuments across Serra while handling rival territory attention.",
        notice = "Original reference only. HIST-09 is not playable in MTA.",
    },
    pt = {
        title = "Grileiros no Retrovisor",
        subtitle = "Levantamento de limites na Serra",
        summary = "Identifique marcos deslocados na Serra sob pressão das facções.",
        notice = "Apenas referência original. O HIST-09 ainda não é jogável no MTA.",
    },
}
local signs_original_summary = {
    en = {
        title = "Avenue Traffic Signs",
        summary = "Inventory 12 avenue traffic signs by scooter using local control targets; closes Act 1 and unlocks the car, Port, and Waterfront.",
        notice = "Original briefing only. Reading does not accept the job, unlock car purchase or grant sector access.",
    },
    pt = {
        title = "Placas da Avenida",
        summary = "Inventariar 12 placas da avenida de motoneta usando controle local; conclui o Ato 1 e libera carro, Porto e Orla.",
        notice = "Apenas briefing original. A leitura não aceita o trabalho, não libera a compra do carro nem concede acesso aos setores.",
    },
}

local read_only_summaries = {
    ["HIST-01"] = facade_original_summary, ["HIST-02"] = drainage_original_summary, ["HIST-03"] = sidewalk_original_brief,
    ["HIST-04"] = signs_original_summary, ["HIST-09"] = serra_original_summary,
}

local read_only_briefings = {["HIST-05"] = bus_original_brief, ["HIST-10"] = works_original_brief, ["HIST-11"] = final_original_brief}

-- Original playable-city clients and authored speakers are distinct.
-- Shared gsa-spec 22772f4b0b93be174cad020a7c0efe2be6624b76. Reference only.
local commissioners = {
    ['HIST-01'] = {'city_hall', 'dona_clara'},
    ['HIST-02'] = {'city_hall', 'eng_arnaldo'},
    ['HIST-03'] = {'university', 'inspetora_bia'},
    ['HIST-04'] = {'city_hall', 'eng_arnaldo'},
    ['HIST-05'] = {'city_hall', 'mestre_bastos'},
    ['HIST-06'] = {'university', 'dona_clara'},
    ['HIST-07'] = {'university', 'eng_arnaldo'},
    ['HIST-08'] = {'city_hall', 'inspetora_bia'},
    ['HIST-09'] = {'city_hall', 'mestre_bastos'},
    ['HIST-10'] = {'city_hall', 'dona_clara'},
    ['HIST-11'] = {'city_hall', 'eng_arnaldo'},
}
local client_names = {city_hall = {en='City Hall',pt='Prefeitura'}, university = {en='University',pt='Universidade'}}
local lead_names = {dona_clara = {en='Dona Clara',pt='Dona Clara'},
    eng_arnaldo = {en='Engineer Arnaldo',pt='Engenheiro Arnaldo'},
    inspetora_bia = {en='Inspector Bia',pt='Inspetora Bia'},
    mestre_bastos = {en='Mestre Bastos',pt='Mestre Bastos'}}
local function showCommissioner(player, mission, language)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lang = language and language:lower() or 'en'
    local role = commissioners[mission]
    if not role or (lang ~= 'en' and lang ~= 'pt') then
        tell(player, 'Usage: /gsastory hist-01..hist-11 commissioner [en|pt]')
        return
    end
    tell(player, mission .. (lang == 'pt' and ' · Cliente: ' or ' · Client: ') .. client_names[role[1]][lang])
    tell(player, (lang == 'pt' and 'Proposta e entrega: ' or 'Proposal and delivery: ') .. lead_names[role[2]][lang])
    tell(player, lang == 'pt' and 'Referência original. A leitura não aceita missão, altera reputação ou paga recompensa.'
        or 'Original reference. Reading does not accept a mission, change reputation or grant a reward.')
end

-- One read-only career overview from committed story states and the existing
-- acceptance/ownership checks. No new prerequisites, rewards or storage.
local career_radars={['HIST-01']='gsastoryguide',['HIST-02']='gsadrainguide',
    ['HIST-03']='gsasidewalkguide',['HIST-04']='gsasignsguide'}
local career_sites={['HIST-01']='gsastorysite',['HIST-02']='gsadrainsite',
    ['HIST-03']='gsasidewalksite',['HIST-04']='gsasignssite'}
local career_deploy={['HIST-03']='gsastorybike',['HIST-04']='gsastoryscooter'}
-- The original tutorial separates collection, custody, Office review and
-- settlement. These are existing port commands, not automated transitions.
local career_field={['HIST-01']='gsastory',['HIST-02']='gsadrain',
    ['HIST-03']='gsasidewalk',['HIST-04']='gsasigns'}
local career_words = {
    en = {
        heading='Act 1: %d/4 delivered. Story rewards: %d Coords, %d XP, %d reputation (not wallet balance).',
        available='Available in story', active='Active', completed='Delivered', locked='Locked',
        resume='Resume: /gsastory %s.', site='If no site is set, stand on foot in a clear level area and use /%s.', site_help='Read-only station preview: /%s preview en; saved anchor offset: /%s status en.', anchor_help='After setup, return to the saved anchor with /%s anchor en or /%s anchor-world en. No survey credit.', deploy='If needed, deploy your owned platform: /%s.', world='Optional private 3D station marker: /%s world. No survey credit.', guide='Optional private radar once a site is set: /%s on. It gives no survey credit.', start='Next: /gsastorystart %s [ordinary|calm].',
        capture_help='Field collection: /%scapture (follow the current station and platform requirements).',
        office_help='Return on foot to the saved anchor: /%soffload. Then /%sredact and /%sreview.',
        delivery_help='Submit with /%sdeliver only after review; no approval is implied.',
        vehicle='Before accepting: buy the %s. Quote %d Coords. /gsastoryshop en',
        bicycle='bicycle', scooter='scooter', car='survey car',
        city='Finish your active City Hall commission before accepting another. /gsacitydrain status',
        university='Finish your active University commission before accepting another. /gsauniversity offers',
        end_act='Act 1 delivered. HIST-05 is not playable in MTA. /gsastory hist-05 for original briefing and practice.',
        bus_active='Last committed HIST-05 assignment: %s. Paid jobs remain blocked. /gsabusclock en',
        bus_expired='Last committed HIST-05 assignment: expired. /gsabusclock en; no settlement is available.',
        bus_on_time='on time', bus_late='late',
        car_owned='Survey car owned. /gsastorycar deploys it for practice.',
        car_quote='Survey car quote: %d Coords. /gsastoryshop en',
        shortfall='You need %d more Coords. No purchase was made.',
        invalid='Campaign or paid receipt could not be verified.', login='Log in to see your career.'
    },
    pt = {
        heading='Ato 1: %d/4 entregues. Recompensas da história: %d Coords, %d XP, %d de reputação (não é saldo).',
        available='Disponível na história', active='Em andamento', completed='Entregue', locked='Bloqueada',
        resume='Retome: /gsastory %s.', site='Se o local ainda não foi definido, use /%s a pé em uma área plana e livre.', site_help='Prévia das estações: /%s preview pt; diferença até a origem salva: /%s status pt. Somente leitura.', anchor_help='Após definir o local, volte à origem salva com /%s anchor pt ou /%s anchor-world pt. Sem crédito de levantamento.', deploy='Se necessário, disponibilize a plataforma que possui: /%s.', world='Marcador 3D privado opcional: /%s world pt. Não concede crédito de levantamento.', guide='Radar privado opcional após definir o local: /%s on pt. Não concede crédito de levantamento.', start='Próxima: /gsastorystart %s [ordinary|calm].',
        capture_help='Coleta de campo: /%scapture (siga a estação atual e os requisitos da plataforma).',
        office_help='Volte a pé à origem salva: /%soffload. Depois, /%sredact e /%sreview.',
        delivery_help='Envie com /%sdeliver somente após a revisão; sem aprovação implícita.',
        vehicle='Antes de aceitar: compre %s. Cotação de %d Coords. /gsastoryshop pt',
        bicycle='a bicicleta', scooter='a motoneta', car='o carro sedã',
        city='Conclua o trabalho ativo da Prefeitura antes de aceitar outro. /gsacitydrain status',
        university='Conclua o trabalho ativo da Universidade antes de aceitar outro. /gsauniversity offers',
        end_act='Ato 1 entregue. HIST-05 ainda não é jogável no MTA. /gsastory hist-05 para briefing e prática.',
        bus_active='Último contrato HIST-05 confirmado: %s. Trabalhos pagos bloqueados. /gsabusclock pt',
        bus_expired='Último contrato HIST-05 confirmado: expirado. /gsabusclock pt; sem entrega disponível.',
        bus_on_time='no prazo', bus_late='atrasado',
        car_owned='Carro sedã próprio. /gsastorycar o disponibiliza para prática.',
        car_quote='Cotação do carro sedã: %d Coords. /gsastoryshop pt',
        shortfall='Faltam %d Coords. Nenhuma compra foi feita.',
        invalid='Não foi possível verificar a campanha ou um recibo de trabalho.', login='Entre na sua conta para consultar a carreira.'
    }
}

addCommandHandler('gsacareer',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local lang=locale and locale:lower() or 'en'
    local w=career_words[lang]
    if not w or extra then tell(player,'Usage / Uso: /gsacareer [en|pt]');return end
    local owner=getPlayerAccount(player)
    if not owner or isGuestAccount(owner) then tell(player,w.login);return end
    local rows,done,total,xp,rep,next_id,next_state={},0,0,0,0,nil,nil
    for i=1,4 do
        local id=string.format('HIST-%02d',i)
        local state,account,why=Story.load(player,id)
        if getPlayerAccount(player)~=owner or (state and account~=owner) then tell(player,w.invalid);return end
        local view=state and P.view(state)
        local status=view and view.state or (why=='mission_locked' and 'locked')
        if not status or not w[status] then tell(player,w.invalid);return end
        rows[i]=id..' · '..read_only_summaries[id][lang].title..' · '..w[status]
        if status=='completed' then
            done=done+1
            total=total+view.story_coords
            xp=xp+view.story_xp
            rep=rep+view.story_reputation
        elseif not next_id then next_id,next_state=id,status end
    end
    local next_lines={}
    if next_state=='active' then
        next_lines[1]=w.resume:format(next_id:lower())
        next_lines[2]=w.site:format(career_sites[next_id])
        if career_deploy[next_id] then next_lines[#next_lines+1]=w.deploy:format(career_deploy[next_id]) end
        next_lines[#next_lines+1]=w.guide:format(career_radars[next_id])
        next_lines[#next_lines+1]=w.world:format(career_radars[next_id])
        next_lines[#next_lines+1]=w.site_help:format(career_sites[next_id],career_sites[next_id])
        next_lines[#next_lines+1]=w.anchor_help:format(career_radars[next_id],career_radars[next_id])
        local field=career_field[next_id]
        next_lines[#next_lines+1]=w.capture_help:format(field)
        next_lines[#next_lines+1]=w.office_help:format(field,field,field)
        next_lines[#next_lines+1]=w.delivery_help:format(field)
    elseif next_state=='available' then
        local platform=required_platforms[next_id]
        local offer
        if platform then
            local account
            offer,account=GSA.story_shop.inspect(player,platform)
            if not offer or account~=owner then tell(player,w.invalid);return end
        end
        if offer and not offer.owned then
            next_lines[1]=w.vehicle:format(w[platform],offer.price)
            if offer.balance<offer.price then next_lines[2]=w.shortfall:format(offer.price-offer.balance) end
        else
            local busy=paidDeskBlock(owner)
            if busy=='paid_city_hall_active' then next_lines[1]=w.city
            elseif busy=='paid_university_active' then next_lines[1]=w.university
            elseif busy then tell(player,w.invalid);return
            else next_lines[1]=w.start:format(next_id:lower()) end
        end
    elseif done==4 then
        local offer,account=GSA.story_shop.inspect(player,'car')
        if not offer or account~=owner then tell(player,w.invalid);return end
        next_lines[1]=w.end_act
        -- A trusted host may already have committed HIST-05. Report that
        -- exact saved clock without creating, resuming or settling it.
        local host=GSA.bus_assignment_host
        local bus,reason
        if host and type(host.snapshot)=='function' then
            bus,reason=host.snapshot(player)
            if getPlayerAccount(player)~=owner or (not bus and reason~='no_active_assignment') then
                tell(player,w.invalid);return
            end
        end
        if bus then
            if bus.status=='expired' and bus.expired==true then next_lines[2]=w.bus_expired
            elseif bus.expired==false and (bus.status=='on_time' or bus.status=='late') then
                next_lines[2]=w.bus_active:format(w['bus_'..bus.status])
            else tell(player,w.invalid);return end
        else
            next_lines[2]=offer.owned and w.car_owned or w.car_quote:format(offer.price)
            if not offer.owned and offer.balance<offer.price then
                next_lines[3]=w.shortfall:format(offer.price-offer.balance)
            end
        end
    else tell(player,w.invalid);return end
    if getPlayerAccount(player)~=owner then tell(player,w.invalid);return end
    tell(player,w.heading:format(done,total,xp,rep))
    for _,line in ipairs(rows) do tell(player,line) end
    for _,line in ipairs(next_lines) do tell(player,line) end
end)

addCommandHandler('gsastory', function(player, _, argument, action, language)
    local mission = argument and argument:upper()
    local read_action = action and action:lower()
    if mission == 'INTRO' then
        if not isElement(player) or getElementType(player) ~= 'player' then return end
        local lang = action and action:lower() or 'en'
        local lines = campaign_intro_lines[lang]
        if not lines or language then
            tell(player, 'Usage / Uso: /gsastory intro [en|pt]')
            return
        end
        for _,line in ipairs(lines) do tell(player,line) end
        return
    end
    if read_action == 'commissioner' then
        showCommissioner(player, mission, language)
        return
    end
    local localized = read_action == 'summary' and read_only_summaries[mission]
        or read_action == 'brief' and read_only_briefings[mission]
        or read_action == 'steps' and mission == 'HIST-01' and facade_original_steps
        or read_action == 'geometry' and mission == 'HIST-01' and facade_original_geometry
    if localized then
        if not isElement(player) or getElementType(player) ~= 'player' then return end
        if read_action == 'steps' or read_action == 'geometry' or (read_action == 'summary' and keys[mission]) then
            local campaign, _, reason = Story.load(player, mission)
            if not campaign then
                if reason ~= 'player_required' then
                    local followup = followups[mission]
                    tell(player, (followup and followup.messages[reason]) or messages[reason])
                end
                return
            end
        end
        local brief = localized[language and language:lower() or 'en']
        if not brief then
            tell(player, 'Usage: /gsastory ' .. mission:lower() .. ' ' .. read_action .. ' [en|pt]')
            return
        end
        local label = brief.subtitle and (brief.title .. ' · ' .. brief.subtitle) or brief.title
        tell(player, mission .. ' · ' .. label)
        if brief.steps then
            for _, step in ipairs(brief.steps) do tell(player, step) end
        else
            tell(player, brief.summary)
        end
        tell(player, brief.notice)
        return
    end
    if answerUnavailableChapter(player, mission, true) then return end
    local followup = followups[mission]
    if followup then
        local campaign, account, reason = Story.load(player, mission)
        if not campaign then
            if reason ~= 'player_required' then tell(player, followup.messages[reason] or messages[reason]) end
        elseif voice_catalogs[mission] and action and action:lower() == 'brief' then
            showOriginalVoices(player, language, campaign, mission)
        elseif campaign.state == 'available' then
            tell(player, string.format('%s: %s is available. /gsastorystart %s [ordinary|calm]',
                mission, followup.title, mission:lower()))
            if followup.brief then tell(player, followup.brief) end
        elseif campaign.state == 'active' then
            Story[followup.show](player, campaign, account)
        else
            local view = P.view(campaign)
            if view.act_1_complete then
                tell(player, string.format('Act 1 complete. %d Coords, %d XP, %d reputation.',
                    view.story_coords, view.story_xp, view.story_reputation))
                Story.tellActOneUnlocks(player)
            else
                local next_step = followup.next_command and (' ' .. followup.next_command) or ''
                tell(player, string.format('%s complete. %d Coords, %d XP, %d reputation. Unlocked %s and %s purchase.%s',
                    mission, view.story_coords, view.story_xp, view.story_reputation, view.unlocked[1], followup.vehicle, next_step))
            end
        end
        return
    end
    local campaign, account, reason = loadCampaign(player, 'ordinary')
    if not campaign then
        if reason ~= 'player_required' then tell(player, messages[reason]) end
        return
    end
    if mission == 'HIST-01' and action and action:lower() == 'brief' then
        showOriginalVoices(player, language, campaign, mission)
        return
    end
    local view = P.view(campaign)
    if view.state == 'available' then
        tell(player, 'HIST-01: Commerce Street Facades is available. /gsastorystart [ordinary|calm]. Backstory: /gsastory intro [en|pt].')
        tell(player, campaign_intro)
        tell(player, facade_brief)
    elseif view.state == 'active' then
        tell(player, 'HIST-01 is active (' .. campaign.variant .. ').')
        local survey, problem = loadSurvey(account)
        if survey then
            showSurvey(player, survey)
            if survey.spotter_challenge then tell(player,'Spotter route: /gsastoryspotters status or clean.') end
        else tell(player, problem) end
    else
        tell(player, string.format('HIST-01 complete. %d Coords, %d XP, %d reputation. Unlocked %s. Use /gsastory hist-02.',
            view.story_coords, view.story_xp, view.story_reputation, view.unlocked[1]))
    end
end)
