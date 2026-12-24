-- Prepared original lens tracker; no native lens, capture, weather or mission state.
GSA=GSA or {}
local A={}
GSA.originalLensContaminationReference=A
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
function A.sequence(seq)
    if type(seq)~='table' or not finite(seq.initial_obstruction) or seq.initial_obstruction<0 or seq.initial_obstruction>1
        or type(seq.steps)~='table' or #seq.steps>1000 then return nil end
    local obstruction,elapsed=seq.initial_obstruction,0
    local result={}
    for _,s in ipairs(seq.steps) do
        if type(s)~='table' then return nil end
        local cleaned=GSA.codec.null
        if s.operation=='rain' then
            if not finite(s.dt_s) or s.dt_s<0 or not finite(s.rain_intensity) or s.rain_intensity<0 or s.rain_intensity>1 then return nil end
            if s.dt_s>0 and s.rain_intensity>0 then
                elapsed=0
                obstruction=math.min(1,obstruction+.08*s.rain_intensity*s.dt_s)
            end
        elseif s.operation=='splatter' then
            if not finite(s.obstruction_delta) or s.obstruction_delta<0 then return nil end
            elapsed=0
            obstruction=math.min(1,obstruction+s.obstruction_delta)
        elseif s.operation=='clean' then
            if not finite(s.dt_s) or s.dt_s<0 or not finite(s.speed_mps) then return nil end
            if math.abs(s.speed_mps)>=.1 then
                elapsed=0
                cleaned=false
            else
                elapsed=elapsed+s.dt_s
                cleaned=elapsed+1e-9>=3
                if cleaned then obstruction,elapsed=0,3 end
            end
        else return nil end
        result[#result+1]={obstruction=obstruction,accumulated_cleaning_s=elapsed,cleaned=cleaned}
    end
    return result
end
