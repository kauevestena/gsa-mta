-- Pure original HIST-08 reference. Rehearsals do not change world weather,
-- expire real contracts, discard observations, or mutate a career.
GSA = GSA or {}
local R = {}
GSA.rain_weather_reference = R

local function calendar_seconds(x)
    return type(x)=='number' and x>=0 and x<math.huge
end

function R.start(before)
    if not calendar_seconds(before) then return nil end
    local day,start=86400,21*3600
    return before + (start-before%day)%day,true,.8
end

function R.manual(mission,active,now,expiry,rain,intensity)
    if type(mission)~='string' or type(active)~='boolean' or type(rain)~='boolean'
        or not calendar_seconds(now) or not calendar_seconds(expiry)
        or not calendar_seconds(intensity) or intensity>1 then return nil end
    local locked=mission=='HIST-08' and active and now<=expiry
    if locked then return true,rain,intensity end
    return false,not rain,rain and 0 or .75
end
