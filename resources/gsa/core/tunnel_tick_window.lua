-- Translate irregular MTA callback timestamps into the original 60 Hz
-- logical tick windows. This does not produce positions, IMU samples, ground
-- contact, stationary evidence, LiDAR returns, or previously missed packets.
GSA = GSA or {}
local Window = {}
GSA.tunnel_tick_window = Window
local wrap, half = 4294967296, 2147483648

local function integer(v, min, max)
    return type(v)=='number' and v>=min and v<=max and v%1==0
end

function Window.new(start_ms, max_span_ms)
    assert(integer(start_ms,0,wrap-1), 'Expected an unsigned native millisecond timestamp')
    assert(integer(max_span_ms,1,1000), 'Supply a bounded maximum bracketing window')
    return {last_ms=start_ms, elapsed_ms=0, last_tick=0, max_span_ms=max_span_ms}
end

function Window.advance(state, now_ms)
    if not integer(now_ms,0,wrap-1) then return nil,'invalid' end
    local elapsed=(now_ms-state.last_ms)%wrap
    if elapsed==0 then return nil,'duplicate' end
    if elapsed>=half then return nil,'stale' end
    local before=state.elapsed_ms
    local after=before+elapsed
    -- tick/60 seconds is exactly tick*50/3 milliseconds. Use integer
    -- numerators so an exact boundary is emitted once, without drift.
    local first,last=state.last_tick+1,math.floor(after*3/50)
    state.last_ms,state.elapsed_ms,state.last_tick=now_ms,after,last
    if elapsed>state.max_span_ms then
        return {before_ms=before,after_ms=after,skipped=last-first+1,discontinuous=true}
    end
    return {before_ms=before,after_ms=after,first=first,last=last}
end

function Window.fraction(window,tick)
    if window.discontinuous or not integer(tick,window.first,window.last) then return nil end
    return (tick*50-window.before_ms*3)/((window.after_ms-window.before_ms)*3)
end
