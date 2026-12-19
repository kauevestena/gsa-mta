-- Mission-local weather. Persist connected progress; never alter the global
-- server weather or enforce the original delivery deadlines.
local Calendar, Story, J = GSA.drainage_calendar, GSA.story, GSA.codec
local Session = {}
GSA.drainage_calendar_session = Session
local anchors = {}

function Session.seed()
    local hour, minute = getTime()
    return Calendar.new_timed(hour, minute, getMinuteDuration())
end

function Session.attach(player, account, calendar)
    anchors[player] = Calendar.valid(calendar)
        and {account=account, calendar=calendar, tick=getTickCount()} or nil
    return calendar
end

local function sample(player)
    local anchor = anchors[player]
    if not anchor then return nil end
    local now = getTickCount()
    local next_clock = Calendar.sample(anchor.calendar, anchor.tick, now)
    if not next_clock then
        -- A reset/backward tick is not elapsed play.
        anchor.tick = now
        if anchor.calendar.version == 2 then return nil end
        return anchor.calendar
    end
    if next_clock.elapsed.real_online_ms == anchor.calendar.elapsed.real_online_ms
        and next_clock.rain_started_online_ms == anchor.calendar.rain_started_online_ms then
        return anchor.calendar
    end
    if not Story.storeDrainageCalendar(anchor.account, anchor.calendar, next_clock) then
        return nil
    end
    anchor.calendar, anchor.tick = next_clock, now
    return next_clock
end

local function resume(player)
    local campaign, account = Story.load(player, 'HIST-02')
    if not campaign or campaign.state ~= 'active' or campaign.variant ~= 'ordinary'
        or not Calendar.valid(campaign.drainage_calendar) then
        anchors[player] = nil
        return nil
    end
    local anchor = anchors[player]
    if not anchor or anchor.account ~= account
        or J.encode(anchor.calendar) ~= J.encode(campaign.drainage_calendar) then
        return Session.attach(player, account, campaign.drainage_calendar)
    end
    return sample(player)
end

function Session.wet(player)
    return Calendar.wet(resume(player))
end

local function release(player)
    sample(player)
    anchors[player] = nil
end

addEventHandler('onPlayerLogin', root, function() resume(source) end)
addEventHandler('onPlayerLogout', root, function() release(source) end)
addEventHandler('onPlayerQuit', root, function() release(source) end)
addEventHandler('onResourceStart', resourceRoot, function()
    for _, player in ipairs(getElementsByType('player')) do resume(player) end
end)
addEventHandler('onResourceStop', resourceRoot, function()
    for player in pairs(anchors) do release(player) end
end)
setTimer(function()
    for player in pairs(anchors) do resume(player) end
end, 30000, 0)

local function clock_text(seconds)
    local day = math.floor(seconds / 86400)
    local minute = math.floor(seconds / 60) % 1440
    local offset = day > 0 and string.format(' (+%dd)', day) or ''
    return string.format('%02d:%02d%s', math.floor(minute / 60), minute % 60, offset)
end

addCommandHandler('gsadrainclock', function(player)
    local campaign, _, why = Story.load(player, 'HIST-02')
    local function tell(message) outputChatBox('[GSA Drainage] '..message, player, 180, 230, 255) end
    if not campaign then
        if why == 'player_required' then return end
        tell('The forecast is available for a newly accepted ordinary drainage survey.')
        return
    end
    if campaign.state ~= 'active' or campaign.variant ~= 'ordinary'
        or not Calendar.valid(campaign.drainage_calendar) then
        tell('No saved forecast for this assignment. Existing surveys and calm mode are unchanged.')
        return
    end
    local saved = resume(player)
    local wet = Calendar.wet(saved)
    local view = Calendar.view(saved, true, wet == true)
    if not view then tell('The forecast clock could not be verified. Your survey is unchanged.'); return end
    tell('Original timeline: now '..clock_text(view.current_game_seconds)..'; rain '
        ..clock_text(view.scheduled_rain_game_seconds)..'; due '..clock_text(view.due_game_seconds)
        ..'; expires '..clock_text(view.expiry_game_seconds)..'.')
    if wet == nil then
        tell('Reference only: this teaching route still uses photos to trigger rain and does not enforce these deadlines.')
    elseif wet then
        tell('Rain counts for this assignment’s new exposures. Use short exposure or slow down. The deadlines are reference only.')
    else
        tell('Dry for this assignment. New exposures use the saved rain clock; deadlines are reference only.')
    end
end)
