-- Original HIST-05 reference corridor in SAO_DATUM_LOCAL_V1, not a placement
-- in San Andreas. A map adapter must supply its declared route projection.
GSA = GSA or {}
local B = {}
GSA.bus_lane = B
local width = 2.25
local day_s,open_s,close_s=86400,36000,57600
local due_after_s,expires_after_s=30*3600,36*3600
local legs = {
    {500900,7400900,500900,7401130},
    {500900,7400900,501130,7400900}
}

local stops={
    {'bus_stop_port_01','port',500906,7401030},
    {'bus_stop_port_02','port',500906,7401070},
    {'bus_stop_port_03','port',500906,7401110},
    {'bus_stop_waterfront_01','waterfront',501030,7400906},
    {'bus_stop_waterfront_02','waterfront',501070,7400906},
    {'bus_stop_waterfront_03','waterfront',501110,7400906}
}

-- Return fresh world geometry for the declared original-map simulation.
-- Reconstruction receives image features and estimated poses, not this data.
function B.reference_stops()
    local out={}
    for i,stop in ipairs(stops) do
        out[i]={id=stop[1],region=stop[2],class='traffic_sign',center_enu_m={stop[3],stop[4],102},
            size_enu_m={0.8,0.8,1.2},tags={'sign','bus_stop'}}
    end
    return out
end

-- Original ENU inventory only. Copy references for read-only practice;
-- the modeled wagon route still uses its own declared projection.
function B.reference_layout()
    local port,waterfront=legs[1],legs[2]
    return {lane_half_width_m=width,legs={
        {id='port',start={port[3],port[4],100},finish={port[1],port[2],100}},
        {id='waterfront',start={waterfront[1],waterfront[2],100},finish={waterfront[3],waterfront[4],100}}
    },stop_signs=B.reference_stops()}
end

function B.required_stop_ids()
    local ids={}
    for i,stop in ipairs(stops) do ids[i]=stop[1] end
    return ids
end

-- A parking reference on the modeled centerline opposite a stop, not
-- the off-lane sign itself. This never qualifies a photo or a visit.
function B.reference_waypoint(label)
    for _,stop in ipairs(stops) do
        local region,number=stop[1]:match('^bus_stop_(%l+)_(%d%d)$')
        if label==region..'-'..number then
            local leg=legs[region=='port' and 1 or 2]
            if region=='port' then
                return {id=stop[1],centerline_east_m=leg[1],centerline_north_m=stop[4]}
            end
            return {id=stop[1],centerline_east_m=stop[3],centerline_north_m=leg[2]}
        end
    end
end

local function finite(x)
    return type(x)=='number' and x==x and math.abs(x)<math.huge
end

local function valid_point(enu)
    return type(enu)=='table' and finite(enu[1]) and finite(enu[2]) and finite(enu[3])
end

function B.is_open(second_of_day)
    return finite(second_of_day) and second_of_day>=open_s and second_of_day<close_s
end

-- Original city contract age uses a continuous game calendar. A lane
-- clock or physical sensor timestamp is not an elapsed contract time.
function B.delivery_clock_status(accepted_s,at_s)
    if not finite(accepted_s) or not finite(at_s) or accepted_s<0 or at_s<accepted_s then return nil end
    local elapsed=at_s-accepted_s
    if elapsed>expires_after_s then return 'expired' end
    if elapsed>due_after_s then return 'late' end
    return 'on_time'
end

-- Hypothetical day-one acceptance. This is a planning aid only; it does
-- not create a contract, follow the live clock, or approve a capture.
function B.delivery_clock_plan(second_of_day)
    if not finite(second_of_day) or second_of_day<0 or second_of_day>=day_s then return nil end
    local first=math.max(open_s,second_of_day)
    if second_of_day>=close_s then first=day_s+open_s end
    local following=(math.floor(first/day_s)+1)*day_s+open_s
    return {first_s=first,following_s=following,first_status=B.delivery_clock_status(second_of_day,first),
        following_status=B.delivery_clock_status(second_of_day,following),
        due_s=second_of_day+due_after_s,expires_s=second_of_day+expires_after_s}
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
