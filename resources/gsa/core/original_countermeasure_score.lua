-- Original countermeasure-to-score projection; no live transaction or encounter.
GSA=GSA or {}
local Join={}
GSA.originalCountermeasureScore=Join
local function zone_id(value) return type(value)=='string' and value:find('%S')~=nil end
local function level(score)
    if score>=100 then return 5 elseif score>=80 then return 4 elseif score>=60 then return 3 elseif score>=40 then return 2 elseif score>=20 then return 1 end
    return 0
end
function Join.new(zones)
    local score=GSA.originalTerritoryScore.new(zones)
    if not score then return nil end
    local service={}
    function service.snapshot() return score.snapshot() end
    function service.advance(input)
        if type(input)~='table' or not zone_id(input.zone) then return nil end
        local effective=GSA.originalF16Reference.attention(input.countermeasures)
        if not effective then return nil end
        local state=score.advance({zone=input.zone,dt_s=input.dt_s,active_capture=input.active_capture,
            gain_multiplier=effective.attention_gain_multiplier,suppressed=effective.suppress_threats})
        if not state then return nil end
        local displayed=0
        for _,row in ipairs(state) do if row.zone_id==input.zone then displayed=level(row.score);break end end
        return {gain_multiplier=effective.attention_gain_multiplier,suppressed=effective.suppress_threats,displayed_level=displayed,zones=state}
    end
    return service
end
