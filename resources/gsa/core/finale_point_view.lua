-- Display policy only. No access to a career, scene, survey or custody.
GSA = GSA or {}
local V = {radius_m=100, spacing_m=2.5, refresh_m=30, limit=18000}
GSA.finale_point_view=V

function V.visibility(requested,completed,unlocked,survey_overlay)
    if type(requested)~='boolean' or type(completed)~='boolean' or type(unlocked)~='boolean'
            or type(survey_overlay)~='boolean' then return nil end
    local enabled=requested and (completed or unlocked)
    return {not enabled,enabled,not enabled and survey_overlay}
end

local function finite(v)
    return type(v)=='number' and v==v and math.abs(v)<math.huge
end

local function point(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

function V.needs_refresh(enabled,anchor,current)
    if enabled~=true or not point(current) then return false end
    if anchor==nil then return true end
    if not point(anchor) then return false end
    local x,y,z=current[1]-anchor[1],current[2]-anchor[2],current[3]-anchor[3]
    return x*x+y*y+z*z>=V.refresh_m*V.refresh_m
end
