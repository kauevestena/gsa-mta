-- Original Port tunnel science-collision geometry in ENU. This is the
-- server-side static surface model, not a playable MTA map or a QC result.
GSA = GSA or {}
local Geometry = {}
GSA.tunnel_surfaces = Geometry

local west,east,north,floor = 500680,500880,7401820,99.575
local middle = (west+east)/2
local surfaces = {}

local function box(id,e,n,u,x,y,z)
    surfaces[#surfaces+1] = {id=id,kind='box',
        min={e-x/2,n-y/2,u-z/2},max={e+x/2,n+y/2,u+z/2}}
end

-- CityLidarCapture.BuildPortLidarDeck and CityPortTunnel.BuildPortTunnel.
-- Pads, lane paint and ceiling strips are visual: do not return ray hits.
box('PortLidarDeck',500500,7401500,99.45,1000,1000,.25)
box('TunnelWall0',middle,north-5,102.5,east-west,.6,6)
box('TunnelWall2',middle,north+5,102.5,east-west,.6,6)
box('TunnelRoof',middle,north,105.35,east-west,10.6,.5)
for index,offset in ipairs({30,100,170}) do
    local height=.04*index
    box('TunnelCheck'..(index-1),west+offset,north,floor+height/2,2,2,height)
end

function Geometry.cast(origin_enu, direction_enu, max_range_m)
    return GSA.lidar.first_surface_hit(origin_enu,direction_enu,surfaces,max_range_m)
end
