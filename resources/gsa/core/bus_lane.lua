-- Original HIST-05 reference corridor in SAO_DATUM_LOCAL_V1, not a placement
-- in San Andreas. A map adapter must supply its declared route projection.
GSA = GSA or {}
local B = {}
GSA.bus_lane = B
local width = 2.25
local legs = {
    {500900,7400900,500900,7401130},
    {500900,7400900,501130,7400900}
}

local function finite(x)
    return type(x)=='number' and x==x and math.abs(x)<math.huge
end

local function valid_point(enu)
    return type(enu)=='table' and finite(enu[1]) and finite(enu[2]) and finite(enu[3])
end

function B.is_open(second_of_day)
    return finite(second_of_day) and second_of_day>=36000 and second_of_day<57600
end

-- Original bounds include the corners and both endpoint extensions; this
-- is a union of two axis-aligned rectangles, not a radial track buffer.
function B.contains(enu)
    if not valid_point(enu) then return false end
    local e,n=enu[1],enu[2]
    for _,leg in ipairs(legs) do
        if e>=leg[1]-width and e<=leg[3]+width and n>=leg[2]-width and n<=leg[4]+width then
            return true
        end
    end
    return false
end

-- Closing bars new entry but allows a vehicle already inside to leave.
-- Sandbox bypasses entry restrictions, never the survey capture window.
function B.may_move(current_enu,candidate_enu,second_of_day,sandbox)
    if not valid_point(current_enu) or not valid_point(candidate_enu)
        or not finite(second_of_day) or second_of_day<0 or second_of_day>=86400 then
        return false,'invalid_route_sample'
    end
    if sandbox==true or B.is_open(second_of_day) or B.contains(current_enu)
        or not B.contains(candidate_enu) then return true end
    return false,'survey_window_closed'
end

-- Only the place-and-time gate; platform, navigation, storage and coverage
-- remain independent checks. Do not treat an accepted position as a survey.
function B.capture_location(enu,second_of_day)
    if not B.is_open(second_of_day) then return false,'survey_window_closed' end
    if not B.contains(enu) then return false,'use_bus_lane' end
    return true
end
