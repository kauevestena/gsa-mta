-- Timed optional work counts connected play, not offline wall time.
-- Keep the saved interval integer and pin the server's minute duration at
-- acceptance; restarting or changing the sky clock cannot alter that rate.
local Clock={}
GSA.optional_contract_clock=Clock
local Period=4294967296
local MaxElapsed=2147483647

local function integer(v,lo,hi)
    return type(v)=='number' and v>=lo and v<=hi and v%1==0
end

function Clock.valid(saved)
    return type(saved)=='table' and saved.version==1
        and integer(saved.real_online_ms,0,MaxElapsed)
        and integer(saved.minute_ms,1,MaxElapsed)
end

function Clock.new(minute_ms)
    if not integer(minute_ms,1,MaxElapsed) then return nil end
    return {version=1,real_online_ms=0,minute_ms=minute_ms}
end

function Clock.sample(saved, before_ms, after_ms)
    if not Clock.valid(saved) or not integer(before_ms,-2147483648,Period-1)
        or not integer(after_ms,-2147483648,Period-1) then return nil,'invalid_clock' end
    -- A process tick can wrap. A reset/backward reading is not a valid
    -- elapsed interval; the adapter must re-anchor across sessions.
    local delta=(after_ms-before_ms)%Period
    if delta>MaxElapsed or saved.real_online_ms>MaxElapsed-delta then
        return nil,'ambiguous_interval'
    end
    return {version=1,real_online_ms=saved.real_online_ms+delta,minute_ms=saved.minute_ms}
end

function Clock.game_seconds(saved)
    if not Clock.valid(saved) then return nil end
    return (60*saved.real_online_ms)/saved.minute_ms
end
