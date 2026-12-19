-- Private HIST-02 calendar data. Neither queries nor transitions set weather,
-- advance rewards, or enforce the original contract's deadlines.
local Clock, Drainage = GSA.optional_contract_clock, GSA.drainage
local Calendar = {}
GSA.drainage_calendar = Calendar

local day_seconds = 24 * 60 * 60
local rain_after_seconds, due_after_seconds, expiry_after_seconds = 10800, 21600, 27000

local function integer(n, lo, hi)
    return type(n) == 'number' and n >= lo and n <= hi and n % 1 == 0
end

function Calendar.valid(value)
    if type(value) ~= 'table' or (value.version ~= 1 and value.version ~= 2)
        or not integer(value.accepted_game_seconds, 0, day_seconds - 60)
        or value.accepted_game_seconds % 60 ~= 0 or not Clock.valid(value.elapsed) then return false end
    local onset = value.rain_started_online_ms
    if onset == nil then return true end
    if value.version ~= 2 or not integer(onset, 0, value.elapsed.real_online_ms) then return false end
    local game_offset = 60 * onset / value.elapsed.minute_ms
    return game_offset >= rain_after_seconds and game_offset <= expiry_after_seconds
end

function Calendar.new(hour, minute, minute_ms)
    if not integer(hour, 0, 23) or not integer(minute, 0, 59) then return nil end
    local elapsed = Clock.new(minute_ms)
    if not elapsed then return nil end
    return {version=1, accepted_game_seconds=(hour * 60 + minute) * 60, elapsed=elapsed}
end

-- Opt-in only: forecast-only saves must not begin changing the photo-count lesson.
function Calendar.new_timed(hour, minute, minute_ms)
    local value = Calendar.new(hour, minute, minute_ms)
    if value then value.version = 2 end
    return value
end

-- Callers supply consecutive samples from the same connected play session.
-- After a reconnect, establish a fresh tick anchor before calling this.
function Calendar.sample(value, before, now)
    if not Calendar.valid(value) then return nil, 'invalid_calendar' end
    local elapsed, reason = Clock.sample(value.elapsed, before, now)
    if not elapsed then return nil, reason end
    local next_clock = {
        version=value.version, accepted_game_seconds=value.accepted_game_seconds,
        elapsed=elapsed, rain_started_online_ms=value.rain_started_online_ms
    }
    if value.version == 2 and value.rain_started_online_ms == nil
        and Calendar.view(next_clock, true, false).starts_rain then
        next_clock.rain_started_online_ms = elapsed.real_online_ms
    end
    return next_clock
end

-- Nil deliberately distinguishes a forecast-only/invalid record from dry.
function Calendar.wet(value)
    if not Calendar.valid(value) or value.version ~= 2 then return nil end
    return value.rain_started_online_ms ~= nil
end

function Calendar.view(value, active, already_raining)
    if not Calendar.valid(value) or type(active) ~= 'boolean'
        or type(already_raining) ~= 'boolean' then return nil end
    local accepted = value.accepted_game_seconds
    local now = accepted + Clock.game_seconds(value.elapsed)
    local expiry = accepted + expiry_after_seconds
    return {
        current_game_seconds=now, due_game_seconds=accepted + due_after_seconds,
        scheduled_rain_game_seconds=accepted + rain_after_seconds, expiry_game_seconds=expiry,
        starts_rain=Drainage.starts_original_rain({
            mission='HIST-02', active=active, already_raining=already_raining,
            accepted_game_seconds=accepted,current_game_seconds=now,expiry_game_seconds=expiry
        })
    }
end
