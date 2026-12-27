-- Detached original city received-event/cleaning trace. No native controls or hazards.
GSA=GSA or {}
local A={}
GSA.originalCityLensCleaningReference=A
local amounts={mud=.28,flyer=.35,pigeon=.16,paint=.45}
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
local function fraction(v) return finite(v) and v>=0 and v<=1 end
function A.sequence(r)
    if type(r)~='table' or not fraction(r.initial_obstruction) or type(r.steps)~='table' or #r.steps>1000 then return nil end
    local obstruction,elapsed,requested=r.initial_obstruction,0,false
    local result={}
    for _,s in ipairs(r.steps) do
        if type(s)~='table' then return nil end
        local cleaned=false
        if s.operation=='request' then
            requested=true
        elseif s.operation=='splatter' then
            local amount=amounts[s.event]
            if not amount then return nil end
            obstruction=math.min(1,obstruction+amount)
            elapsed=0
        elseif s.operation=='tick' then
            if not finite(s.dt_s) or s.dt_s<0 or not finite(s.speed_mps)
                or type(s.held)~='boolean' or type(s.warning)~='boolean' then return nil end
            if s.warning or obstruction<=0 or not (requested or s.held) or math.abs(s.speed_mps)>=.1 then
                elapsed=0
            else
                elapsed=elapsed+s.dt_s
                if elapsed+1e-9>=3 then obstruction,elapsed,requested,cleaned=0,3,false,true end
            end
        else return nil end
        result[#result+1]={obstruction,elapsed,requested,cleaned}
    end
    return result
end
-- Only the persistent tracker value is serialized; no scene input latch is represented.
function A.tracker_snapshot(obstruction,elapsed)
    if not fraction(obstruction) or not finite(elapsed) or elapsed<0 or elapsed>3 then return nil end
    return {lens_obstruction=obstruction}
end
function A.restore_tracker(record)
    if type(record)~='table' or not fraction(record.lens_obstruction) then return nil end
    return {obstruction=record.lens_obstruction,cleaning_seconds=0}
end
