-- Private navigation to the next committed synthetic HIST-01/02/03/04 station.
-- No map placement, observation, account write or campaign credit.
local Story,A,D,W,G,J=GSA.story,GSA.story_survey,GSA.drainage,GSA.sidewalk,GSA.signs,GSA.codec
local sessions={}
local profiles={
    facade={mission='HIST-01',key='gsa.story.hist01.survey.v1',campaign='gsa.story.hist01.v1',
        restore=function(raw)return A.restore(J.decode(raw))end,
        target=function(survey)
            local report=A.inspect(survey)
            return report.next_station or survey.anchor,report.next_feature_id or 'site anchor (offload / Office)'
        end},
    drainage={mission='HIST-02',key='gsa.story.hist02.survey.v1',campaign='gsa.story.hist02.v1',
        restore=function(raw,campaign)
            local survey=D.restore(J.decode(raw),campaign.variant)
            local cal=campaign.drainage_calendar
            local expected=campaign.variant=='ordinary' and type(cal)=='table' and cal.version==2 and D.captured_weather_model or nil
            assert(survey.weather_model==expected,'Drainage weather model mismatch')
            return survey
        end,
        target=function(survey)
            local report=D.inspect(survey)
            return report.next_position or survey.anchor,report.next_position and (report.next_side..' view for '..report.next_feature_id)
                or 'site anchor (offload / Office)'
        end},
    sidewalk={mission='HIST-03',key='gsa.story.hist03.survey.v1',campaign='gsa.story.hist03.v1',
        restore=function(raw)return W.restore(J.decode(raw))end,
        target=function(survey)
            local report=W.inspect(survey)
            if report.next_control then
                return report.next_control,'Published control pass '..report.next_control_pass
            end
            if report.next_position then
                return report.next_position,string.format('Sidewalk segment %02d pass %d',report.next_segment,report.next_pass)
            end
            return survey.anchor,'site anchor (offload / Office)'
        end},
    signs={mission='HIST-04',key='gsa.story.hist04.survey.v1',campaign='gsa.story.hist04.v1',
        restore=function(raw)return G.restore(J.decode(raw))end,
        target=function(survey)
            local report=G.inspect(survey)
            local station=report.next_control or report.next_station
            if station then return station.position,station.feature_id..' '..station.side..' view' end
            return survey.anchor,'site anchor (offload / Office)'
        end}
}
local function tell(player,text)outputChatBox('[GSA Story Guide] '..text,player,180,230,255)end
local function destroy(s)
    local marker=s.marker;s.marker=nil
    if marker and isElement(marker) then destroyElement(marker) end
end
local function stop(player)
    local s=sessions[player]
    if not s then return end
    sessions[player]=nil
    destroy(s)
    if s.timer and isTimer(s.timer) then killTimer(s.timer) end
end
local function owner(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local function scope(player,survey)
    return survey.interior==0 and getElementDimension(player)==survey.dimension and getElementInterior(player)==0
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
    if raw==s.raw and campaign_raw==s.campaign_raw and s.survey and scope(player,s.survey) and isElement(s.marker) then return true end
    local ok,survey=pcall(profile.restore,raw,campaign)
    if not ok or not scope(player,survey) then stop(player);return false end
    local target,label=profile.target(survey)
    if owner(player)~=s.owner or getAccountData(s.owner,profile.key)~=raw or getAccountData(s.owner,profile.campaign)~=campaign_raw or owner(player)~=s.owner then
        stop(player);return false
    end
    if s.target and s.target[1]==target[1] and s.target[2]==target[2] and s.target[3]==target[3]
        and s.label==label and scope(player,survey) and isElement(s.marker) then
        s.raw,s.survey,s.campaign_raw=raw,survey,campaign_raw;return true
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
    s.raw,s.survey,s.target,s.label,s.campaign_raw=raw,survey,target,label,campaign_raw
    tell(player,'Private radar dot: '..label..'. Synthetic field guidance, not an observed feature or approval.')
    return true
end
local function command(profile,cmd,player,action,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    if extra or (action~='on' and action~='off' and action~='status') then
        tell(player,'Use /'..cmd..' on, off or status during active '..profile.mission..'.');return
    end
    if action=='off' then
        if sessions[player] and sessions[player].profile==profile then stop(player)end
        tell(player,'Private story guide cleared.');return
    end
    local existing=sessions[player]
    if action=='status' then
        if existing and existing.profile==profile and refresh(player,existing) then tell(player,'Current guide: '..existing.label..'.')
        else tell(player,'Private story guide is off.');end
        return
    end
    if existing then
        if existing.profile~=profile then stop(player)
        elseif refresh(player,existing) then tell(player,'Private story guide is already on.');return end
    end
    local a=owner(player)
    if not a then tell(player,'Log in and accept '..profile.mission..' first.');return end
    local s={owner=a,profile=profile}
    sessions[player]=s
    if not refresh(player,s) then tell(player,'Set up an active outdoor '..profile.mission..' survey site in this dimension first.');return end
    local timer=setTimer(function()refresh(player,s)end,1000,0)
    if not timer then stop(player);tell(player,'Private guide timer unavailable. Use /gsastory.');return end
    s.timer=timer
end
addCommandHandler('gsastoryguide',function(player,_,action,extra)
    return command(profiles.facade,'gsastoryguide',player,action,extra)
end)
addCommandHandler('gsadrainguide',function(player,_,action,extra)
    return command(profiles.drainage,'gsadrainguide',player,action,extra)
end)
addCommandHandler('gsasidewalkguide',function(player,_,action,extra)
    return command(profiles.sidewalk,'gsasidewalkguide',player,action,extra)
end)
addCommandHandler('gsasignsguide',function(player,_,action,extra)
    return command(profiles.signs,'gsasignsguide',player,action,extra)
end)
for _,event in ipairs({'onPlayerLogin','onPlayerLogout','onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function()stop(source)end)
end
addEventHandler('onResourceStop',resourceRoot,function()
    for player in pairs(sessions) do stop(player)end
end)
