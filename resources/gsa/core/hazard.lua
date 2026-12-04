-- Contract hazards (PLAY-02, PLAY-04). On the hazardous variant, acquiring
-- inside a contract's exposed zone interrupts acquisition once: automatic
-- capture or the profiler stops and new acquisition is refused for hold_s,
-- then the hazard clears. The calm variant is never interrupted. Hazards
-- never read or change observations, QC, payment or unlocks.
local H={}
GSA=GSA or {}
GSA.hazard=H

function H.new() return {phase='armed'} end
-- east/north: metres relative to the survey anchor.
function H.inside(hazard,east,north)
    local z=hazard.zone
    return east>=z.min[1] and east<=z.max[1] and north>=z.min[2] and north<=z.max[2]
end
-- Advance one sample. Returns 'interrupt', 'recover' or nil. A clock that
-- runs backwards ends the hold rather than extending it.
function H.step(h,hazard,calm,acquiring,east,north,now_ms)
    if not hazard then return nil end
    if h.phase=='holding' then
        if calm or now_ms>=h.until_ms or now_ms<h.since_ms then h.phase='cleared';return 'recover' end
        return nil
    end
    if calm or h.phase~='armed' or not acquiring or not east then return nil end
    if H.inside(hazard,east,north) then
        h.phase='holding';h.since_ms=now_ms;h.until_ms=now_ms+math.floor(hazard.hold_s*1000+0.5)
        return 'interrupt'
    end
    return nil
end
function H.holding(h) return h.phase=='holding' end
function H.remaining_s(h,now_ms)
    if h.phase~='holding' then return 0 end
    return math.max(0,math.ceil((h.until_ms-now_ms)/1000))
end
