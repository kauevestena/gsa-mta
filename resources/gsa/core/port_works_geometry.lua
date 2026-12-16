-- Numerical reference for the original HIST-10 map frame. No physical map
-- placement, campaign unlock, or estimated vehicle pose is selected here.
GSA = GSA or {}
local W = {}
GSA.port_works_geometry = W

local west, east, south, north = 500220, 500320, 7401360, 7401460
local corner_height = 100
local starts = {{west,south}, {east,south}, {east,north}, {west,north}}
local pads = {{east+7,south,corner_height}, {west-7,north,corner_height}}
local stations = {}
for side = 1, 4 do
    local a, b = starts[side], starts[side%4 + 1]
    for index = 0, 9 do
        stations[#stations+1] = {a[1] + (b[1]-a[1])*index/10,
            a[2] + (b[2]-a[2])*index/10, corner_height+0.28}
    end
end

local function finite(value)
    return type(value) == 'number' and value == value
        and value > -math.huge and value < math.huge
end

local function valid(p)
    return type(p) == 'table' and finite(p[1]) and finite(p[2]) and finite(p[3])
end

local function distance_sq(a,b)
    local x,y,z = a[1]-b[1], a[2]-b[2], a[3]-b[3]
    return x*x + y*y + z*z
end

function W.station(index)
    if not finite(index) or index%1 ~= 0 or index < 0 or index >= #stations then return nil end
    local s = stations[index+1]
    return {s[1], s[2], s[3]}
end

function W.nearest_station(position)
    if not valid(position) then return nil end
    local nearest, best = nil, math.huge
    for i, station in ipairs(stations) do
        local d = distance_sq(position, station)
        -- Preserve the original first-on-tie ordering, including corner wrap.
        if d < best then nearest, best = i-1, d end
    end
    return nearest
end

function W.upload_pad_at(position)
    if not valid(position) then return nil end
    for i, center in ipairs(pads) do
        if distance_sq(position, center) <= 25 then return i-1 end
    end
    return nil
end

function W.is_survey_lane(position, tolerance)
    if not valid(position) then return false end
    if tolerance == nil then tolerance = 0 end
    if not finite(tolerance) or tolerance < 0 then return false end
    local e, n, u = position[1], position[2], position[3]
    local width = 3 + tolerance
    if u < 98-tolerance or u > 103+tolerance or e < west-width or e > east+width
            or n < south-width or n > north+width then return false end
    return math.min(math.abs(e-west), math.abs(e-east), math.abs(n-south), math.abs(n-north)) <= width
end
