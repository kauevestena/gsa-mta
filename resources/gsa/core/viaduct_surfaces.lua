-- Original Port viaduct local scientific collision subset. The adapter
-- does not replace an engine-wide world raycast or create a playable map.
GSA = GSA or {}
local Geometry = {}
GSA.viaduct_surfaces = Geometry
local Lidar = assert(GSA.lidar)
local surfaces = {}

local function add(id,min,max)
    surfaces[#surfaces+1] = {id=id,kind='box',min=min,max=max}
end

local function centered(id,e,n,u,w,d,h)
    add(id,{e-w/2,n-d/2,u-h/2},{e+w/2,n+d/2,u+h/2})
end

-- Refer to pinned CityLidarCapture.BuildPortLidarDeck and
-- CityPortViaduct.BuildPortViaduct. Do not include overlay paint,
-- decorative parapets, markers, labels or the asphalt overlay.
centered('PortLidarDeck',500500,7401500,99.45,1000,1000,.25)
centered('PortViaductDeck',500680,7401200,106.10,100,10,1)
for i,east in ipairs({500635,500680,500725}) do
    for _,side in ipairs({-1,1}) do
        centered('PortViaductPier'..(i-1)..'_'..side,east,7401200+side*4.3,102.6,1.1,1.1,6)
    end
end
for i,east in ipairs({500650,500680,500710}) do
    local bottom = ({105.52,105.48,105.44})[i]
    add('ViaductCheckPanel'..(i-1),{east-1,7401199,bottom},{east+1,7401201,105.60})
end
for i,east in ipairs({500622,500680,500738}) do
    local top = ({100.8,101.0,101.2})[i]
    add('PortViaductControlV0'..i,{east-.175,7401203-.175,99.575},{east+.175,7401203+.175,top})
end

function Geometry.cast(origin_enu,direction_enu,max_range_m)
    return Lidar.first_surface_hit(origin_enu,direction_enu,surfaces,max_range_m)
end
