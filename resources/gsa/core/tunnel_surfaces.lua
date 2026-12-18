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

-- Z-up local authoring frame: origin is the west portal reference, east
-- along the tunnel and north to the driver's left when driving east.
-- Visual marks and the survey checks must not become vehicle obstacles.
function Geometry.authored_boxes()
    local origin_e,origin_n,origin_u=west-24,north,100
    local result={}
    local function add(id,center,extent,material,vehicle_collision)
        result[#result+1]={id=id,center_m=center,size_m=extent,material=material,
            vehicle_collision=vehicle_collision}
    end
    -- Local authoring deck only: a 12 m lead-in past each portal stop.
    -- This export does not replace the original larger science deck.
    add('CourseDeck',{middle-origin_e,0,floor-origin_u-.125},{272,10.6,.25},'road',true)
    for i=2,#surfaces do
        local shape=surfaces[i]
        local a,b=shape.min,shape.max
        local plate=shape.id:sub(1,11)=='TunnelCheck'
        add(shape.id,{(a[1]+b[1])/2-origin_e,(a[2]+b[2])/2-origin_n,(a[3]+b[3])/2-origin_u},
            {b[1]-a[1],b[2]-a[2],b[3]-a[3]},plate and 'survey_plate' or 'concrete',not plate)
    end
    for i,e in ipairs({west-24,middle,east+24}) do
        add('TunnelPad'..(i-1),{e-origin_e,0,floor-origin_u+.02},{3,3.8,.03},
            i==2 and 'blue_offload' or 'orange_stop',false)
    end
    for i,dn in ipairs({-2,2}) do
        add('SurveyLaneEdge'..i,{middle-origin_e,dn,floor-origin_u+.015},{248,.12,.025},'orange_stop',false)
    end
    for offset=8,199,16 do
        add('CeilingStrip'..offset,{west+offset-origin_e,0,105.05-origin_u},{3.2,1.4,.12},'ceiling_strip',false)
    end
    return result
end

function Geometry.cast(origin_enu, direction_enu, max_range_m)
    return GSA.lidar.first_surface_hit(origin_enu,direction_enu,surfaces,max_range_m)
end
