-- Private navigation to the next committed synthetic HIST-01/02/03/04 station.
-- No map placement, observation, account write or campaign credit.
local Story,A,D,W,G,J=GSA.story,GSA.story_survey,GSA.drainage,GSA.sidewalk,GSA.signs,GSA.codec
local sessions={}
local words={
    en={anchor='site anchor (offload / Office)',view='%s view for %s',control='Published control pass %s',
        segment='Sidewalk segment %02d pass %d',sign='%s %s view',
        dot='Private radar dot: %s. Synthetic field guidance, not an observed feature or approval.',
        current='Current guide: %s.',off='Private story guide is off.',cleared='Private story guide cleared.',
        world='Private 3D station marker enabled; it gives no survey credit.',return_anchor='Private guide returning to the saved site anchor; no survey credit.',already='Private story guide is already on.',login='Log in and accept %s first.',
        site='Set up an active outdoor %s survey site in this dimension first.',
        timer='Private guide timer unavailable. Use /gsastory.'},
    pt={anchor='origem do trabalho (descarga / escritório)',view='vista %s de %s',control='Controle publicado, passagem %s',
        segment='Trecho de calçada %02d, passagem %d',sign='%s, vista %s',
        dot='Radar privado: %s. Orientação de campo sintética, não é observação nem aprovação.',
        current='Guia atual: %s.',off='O guia privado está desligado.',cleared='Guia privado desativado.',
        world='Marcador 3D privado da estação ativado; não concede crédito de levantamento.',return_anchor='Guia privado de retorno à origem salva; sem crédito de levantamento.',already='O guia privado já está ligado.',login='Entre na conta e aceite %s primeiro.',
        site='Defina primeiro um local externo ativo de %s nesta dimensão.',
        timer='Temporizador do guia indisponível. Use /gsastory.'}
}
local function side_label(side,lang)
    if lang~='pt' then return side end
    return ({west='oeste',east='leste',north='norte',south='sul',left='esquerda',right='direita'})[side] or side
end
local profiles={
    facade={mission='HIST-01',custody=GSA.story_photo_custody,key='gsa.story.hist01.survey.v1',campaign='gsa.story.hist01.v1',
        restore=function(raw)return A.restore(J.decode(raw))end,
        target=function(survey,lang)
            local report=A.inspect(survey)
            return report.next_station or survey.anchor,report.next_feature_id or words[lang].anchor
        end},
    drainage={mission='HIST-02',custody=GSA.drainage_story_custody,key='gsa.story.hist02.survey.v1',campaign='gsa.story.hist02.v1',
        restore=function(raw,campaign)
            local survey=D.restore(J.decode(raw),campaign.variant)
            local cal=campaign.drainage_calendar
            local expected=campaign.variant=='ordinary' and type(cal)=='table' and cal.version==2 and D.captured_weather_model or nil
            assert(survey.weather_model==expected,'Drainage weather model mismatch')
            return survey
        end,
        target=function(survey,lang)
            local report=D.inspect(survey)
            return report.next_position or survey.anchor,report.next_position and words[lang].view:format(side_label(report.next_side,lang),report.next_feature_id)
                or words[lang].anchor
        end},
    sidewalk={mission='HIST-03',custody=GSA.sidewalk_story_custody,key='gsa.story.hist03.survey.v1',campaign='gsa.story.hist03.v1',
        restore=function(raw)return W.restore(J.decode(raw))end,
        target=function(survey,lang)
            local report=W.inspect(survey)
            if report.next_control then
                return report.next_control,words[lang].control:format(report.next_control_pass)
            end
            if report.next_position then
                return report.next_position,words[lang].segment:format(report.next_segment,report.next_pass)
            end
            return survey.anchor,words[lang].anchor
        end},
    signs={mission='HIST-04',custody=GSA.signs_story_custody,key='gsa.story.hist04.survey.v1',campaign='gsa.story.hist04.v1',
        restore=function(raw)return G.restore(J.decode(raw))end,
        target=function(survey,lang)
            local report=G.inspect(survey)
            local station=report.next_control or report.next_station
            if station then return station.position,words[lang].sign:format(station.feature_id,side_label(station.side,lang)) end
            return survey.anchor,words[lang].anchor
        end}
}
local function tell(player,text)outputChatBox('[GSA Story Guide] '..text,player,180,230,255)end
local function destroy_world(s)
    local marker=s.world_marker;s.world_marker=nil
    if marker and isElement(marker) then destroyElement(marker) end
end
local function destroy(s)
    local marker=s.marker;s.marker=nil
    if marker and isElement(marker) then destroyElement(marker) end
    destroy_world(s)
end
-- Presentation snapshot contains the public guide label and verified aggregate exposure counts.
-- No account ID, field coordinates, observations or protected data leave
-- the server. No client event is registered to request or alter it.
local function publish(player,s)
    local returning=s.anchor or s.label==words[s.lang].anchor
    local frames=#s.survey.exposures
    local fingerprint=table.concat({s.profile.mission,s.lang,s.label,tostring(returning),tostring(s.world),tostring(frames),tostring(s.pending),tostring(s.protected)},'|')
    if s.published==fingerprint then return end
    if triggerClientEvent(player,'gsa:storyGuideView',resourceRoot,{active=true,
        mission=s.profile.mission,locale=s.lang,label=s.label,returning=returning==true,world=s.world==true,frames=frames,pending=s.pending,protected=s.protected}) then
        s.published=fingerprint
    end
end
local function stop(player)
    local s=sessions[player]
    if not s then return end
    sessions[player]=nil
    destroy(s)
    if s.timer and isTimer(s.timer) then killTimer(s.timer) end
    if isElement(player) then triggerClientEvent(player,'gsa:storyGuideView',resourceRoot,{active=false}) end
end
local function owner(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local function scope(player,survey)
    return survey.interior==0 and getElementDimension(player)==survey.dimension and getElementInterior(player)==0
end
-- The optional 3D corona is presentation only: same public station,
-- private at creation, no marker-hit handler or evidence writes.
local function sync_world(player,s,target,survey,raw,campaign_raw)
    if not s.world then destroy_world(s);return true end
    if s.world_marker and isElement(s.world_marker) then return true end
    local marker=createMarker(target[1],target[2],target[3],'corona',0.8,95,215,235,180,player)
    if not marker then stop(player);return false end
    s.world_marker=marker
    if not setElementDimension(marker,survey.dimension)
        or owner(player)~=s.owner or not scope(player,survey)
        or getAccountData(s.owner,s.profile.key)~=raw
        or getAccountData(s.owner,s.profile.campaign)~=campaign_raw or owner(player)~=s.owner then
        stop(player);return false
    end
    return true
end
-- Only a verified immutable protected prefix can be subtracted from
-- the committed field count. A corrupt receipt is unknown, never zero.
local function custody_counts(profile,survey)
    local frames=#survey.exposures
    if survey.protection==nil then return frames,0 end
    local function digest(bytes)
        local value=hash('sha256',bytes)
        return type(value)=='string' and value:lower() or nil
    end
    local ok,protected=pcall(profile.custody.open,survey,survey.protection,digest)
    if not ok or not protected then return false,false end
    return frames-#protected.exposures,#protected.exposures
end
local function refresh(player,s)
    if sessions[player]~=s then return false end
    if owner(player)~=s.owner or isPedDead(player) then stop(player);return false end
    local profile=s.profile
    local campaign,account,_,_,campaign_raw=Story.load(player,profile.mission)
    if not campaign or campaign.state~='active' or type(campaign_raw)~='string' or account~=s.owner or owner(player)~=s.owner then
        stop(player);return false
    end
    local raw=getAccountData(s.owner,profile.key)
    if type(raw)~='string' or owner(player)~=s.owner or getAccountData(s.owner,profile.campaign)~=campaign_raw or owner(player)~=s.owner then stop(player);return false end
    -- Unchanged verified snapshot needs only its boundary and owner check,
    -- not recomputing projections for every exposure on every poll.
    if raw==s.raw and campaign_raw==s.campaign_raw and s.survey and scope(player,s.survey) and isElement(s.marker) and (not s.world or (s.world_marker and isElement(s.world_marker))) then publish(player,s);return true end
    local ok,survey=pcall(profile.restore,raw,campaign)
    if not ok or not scope(player,survey) then stop(player);return false end
    local pending,protected=custody_counts(profile,survey)
    local target,label
    if s.anchor then target,label=survey.anchor,words[s.lang].anchor else target,label=profile.target(survey,s.lang) end
    if owner(player)~=s.owner or getAccountData(s.owner,profile.key)~=raw or getAccountData(s.owner,profile.campaign)~=campaign_raw or owner(player)~=s.owner then
        stop(player);return false
    end
    if s.target and s.target[1]==target[1] and s.target[2]==target[2] and s.target[3]==target[3]
        and scope(player,survey) and isElement(s.marker) then
        if not sync_world(player,s,target,survey,raw,campaign_raw) then return false end
        s.raw,s.survey,s.campaign_raw,s.pending,s.protected=raw,survey,campaign_raw,pending,protected
        if s.label~=label then s.label=label;tell(player,words[s.lang].dot:format(label))end
        publish(player,s)
        return true
    end
    destroy(s)
    -- visibleTo is specified at creation; no broadcast blip even transiently.
    local marker=createBlip(target[1],target[2],target[3],0,2,95,215,235,255,0,350,player)
    if not marker then stop(player);return false end
    s.marker=marker
    if not setElementDimension(marker,survey.dimension)
        or owner(player)~=s.owner or not scope(player,survey)
        or getAccountData(s.owner,profile.key)~=raw or getAccountData(s.owner,profile.campaign)~=campaign_raw or owner(player)~=s.owner then
        stop(player);return false
    end
    if not sync_world(player,s,target,survey,raw,campaign_raw) then return false end
    s.raw,s.survey,s.target,s.label,s.campaign_raw,s.pending,s.protected=raw,survey,target,label,campaign_raw,pending,protected
    tell(player,words[s.lang].dot:format(label))
    publish(player,s)
    return true
end
local function command(profile,cmd,player,action,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local existing=sessions[player]
    local lang=locale and locale:lower() or (existing and existing.profile==profile and existing.lang) or 'en'
    local w=words[lang]
    if extra or not w or (action~='on' and action~='world' and action~='anchor' and action~='anchor-world' and action~='off' and action~='status') then
        tell(player,'Usage / Uso: /'..cmd..' on|world|anchor|anchor-world|off|status [en|pt] ('..profile.mission..').');return
    end
    if action=='off' then
        if existing and existing.profile==profile then stop(player)end
        tell(player,w.cleared);return
    end
    if existing and existing.profile==profile then
        if existing.lang~=lang then
            -- Re-evaluate the label without replacing the private target.
            existing.lang=lang;existing.raw=nil
        end
        if action~='status' then
            local desired_world=action=='world' or action=='anchor-world'
            local desired_anchor=action=='anchor' or action=='anchor-world'
            if existing.world~=desired_world or existing.anchor~=desired_anchor then
                existing.world=desired_world;existing.anchor=desired_anchor;existing.raw=nil
            end
        end
    end
    if action=='status' then
        if existing and existing.profile==profile and refresh(player,existing) then tell(player,w.current:format(existing.label))
        else tell(player,w.off)end
        return
    end
    if existing then
        if existing.profile~=profile then stop(player)
        elseif refresh(player,existing) then tell(player,existing.anchor and w.return_anchor or (existing.world and w.world or w.already));return end
    end
    local a=owner(player)
    if not a then tell(player,w.login:format(profile.mission));return end
    local s={owner=a,profile=profile,lang=lang,world=action=='world' or action=='anchor-world',anchor=action=='anchor' or action=='anchor-world'}
    sessions[player]=s
    if not refresh(player,s) then tell(player,w.site:format(profile.mission));return end
    local timer=setTimer(function()refresh(player,s)end,1000,0)
    if not timer then stop(player);tell(player,w.timer);return end
    s.timer=timer
    if s.anchor then tell(player,w.return_anchor) elseif s.world then tell(player,w.world)end
end
addCommandHandler('gsastoryguide',function(player,_,action,locale,extra)
    return command(profiles.facade,'gsastoryguide',player,action,locale,extra)
end)
addCommandHandler('gsadrainguide',function(player,_,action,locale,extra)
    return command(profiles.drainage,'gsadrainguide',player,action,locale,extra)
end)
addCommandHandler('gsasidewalkguide',function(player,_,action,locale,extra)
    return command(profiles.sidewalk,'gsasidewalkguide',player,action,locale,extra)
end)
addCommandHandler('gsasignsguide',function(player,_,action,locale,extra)
    return command(profiles.signs,'gsasignsguide',player,action,locale,extra)
end)
for _,event in ipairs({'onPlayerLogin','onPlayerLogout','onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function()stop(source)end)
end
addEventHandler('onResourceStop',resourceRoot,function()
    for player in pairs(sessions) do stop(player)end
end)
