-- Private navigation to the next committed synthetic HIST-01 station.
-- No map placement, observation, account write or campaign credit.
local Story,A,J=GSA.story,GSA.story_survey,GSA.codec
local sessions={}
local KEY='gsa.story.hist01.survey.v1'
local CAMPAIGN='gsa.story.hist01.v1'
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
    local campaign,account,_,_,campaign_raw=Story.load(player,'HIST-01')
    if not campaign or campaign.state~='active' or type(campaign_raw)~='string' or account~=s.owner or owner(player)~=s.owner then
        stop(player);return false
    end
    local raw=getAccountData(s.owner,KEY)
    if type(raw)~='string' or owner(player)~=s.owner or getAccountData(s.owner,CAMPAIGN)~=campaign_raw or owner(player)~=s.owner then stop(player);return false end
    -- Unchanged verified snapshot needs only its boundary and owner check,
    -- not recomputing projections for every exposure on every poll.
    if raw==s.raw and s.survey and scope(player,s.survey) and isElement(s.marker) then return true end
    local ok,survey=pcall(function()return A.restore(J.decode(raw))end)
    if not ok or not scope(player,survey) then stop(player);return false end
    local report=A.inspect(survey)
    local target=report.next_station or survey.anchor
    local label=report.next_feature_id or 'site anchor (offload / Office)'
    if owner(player)~=s.owner or getAccountData(s.owner,KEY)~=raw or getAccountData(s.owner,CAMPAIGN)~=campaign_raw or owner(player)~=s.owner then
        stop(player);return false
    end
    if s.target and s.target[1]==target[1] and s.target[2]==target[2] and s.target[3]==target[3]
        and s.label==label and scope(player,survey) and isElement(s.marker) then
        s.raw,s.survey=raw,survey;return true
    end
    destroy(s)
    -- visibleTo is specified at creation; no broadcast blip even transiently.
    local marker=createBlip(target[1],target[2],target[3],0,2,95,215,235,255,0,350,player)
    if not marker then stop(player);return false end
    s.marker=marker
    if not setElementDimension(marker,survey.dimension)
        or owner(player)~=s.owner or not scope(player,survey)
        or getAccountData(s.owner,KEY)~=raw or getAccountData(s.owner,CAMPAIGN)~=campaign_raw or owner(player)~=s.owner then
        stop(player);return false
    end
    s.raw,s.survey,s.target,s.label=raw,survey,target,label
    tell(player,'Private radar dot: '..label..'. Synthetic field guidance, not an observed feature or approval.')
    return true
end
addCommandHandler('gsastoryguide',function(player,_,action,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    if extra or (action~='on' and action~='off' and action~='status') then
        tell(player,'Use /gsastoryguide on, off or status during active HIST-01.');return
    end
    if action=='off' then stop(player);tell(player,'Private story guide cleared.');return end
    local existing=sessions[player]
    if action=='status' then
        if existing and refresh(player,existing) then tell(player,'Current guide: '..existing.label..'.')
        else tell(player,'Private story guide is off.');end
        return
    end
    if existing then
        if refresh(player,existing) then tell(player,'Private story guide is already on.');return end
    end
    local a=owner(player)
    if not a then tell(player,'Log in and accept HIST-01 first.');return end
    local s={owner=a}
    sessions[player]=s
    if not refresh(player,s) then tell(player,'Set up an active outdoor HIST-01 survey site in this dimension first.');return end
    local timer=setTimer(function()refresh(player,s)end,1000,0)
    if not timer then stop(player);tell(player,'Private guide timer unavailable. Use /gsastory.');return end
    s.timer=timer
end)
for _,event in ipairs({'onPlayerLogin','onPlayerLogout','onPlayerQuit','onPlayerWasted','onElementDimensionChange','onElementInteriorChange'}) do
    addEventHandler(event,root,function()stop(source)end)
end
addEventHandler('onResourceStop',resourceRoot,function()
    for player in pairs(sessions) do stop(player)end
end)
