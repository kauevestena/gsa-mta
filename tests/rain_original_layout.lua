local root,file,crop_file,stations_file=assert(arg[1]),assert(arg[2]),assert(arg[3]),assert(arg[4])
dofile(root..'/core/codec.lua')
dofile(root..'/core/rain_reference_layout.lua')
local f=assert(io.open(file,'rb'))
local fixture=assert(GSA.codec.decode(assert(f:read('*a'))))
assert(f:close())
local L=GSA.rain_reference_layout
local layout=L.read()
assert(fixture.suite=='hist-08-original-layout/0.1.0')
assert(fixture.mission=='HIST-08' and fixture.area=='waterfront_rain_avenue' and fixture.surface=='rain_avenue')
local function same(a,b)
    assert(#a==#b)
    for i,v in ipairs(a) do assert(b[i]==v) end
end
assert(#layout.centerline==2 and #fixture.centerline_enu_m==2)
for i,point in ipairs(layout.centerline) do same(point,fixture.centerline_enu_m[i]) end
assert(layout.extension==fixture.approach_extension_each_end_m and layout.half_width==fixture.survey_lane_half_width_m
    and layout.road_width==fixture.road_surface_width_m)
same(layout.open_up,fixture.survey_lane_open_height_m)
assert(#layout.pads==4 and #fixture.upload_pads_enu_m==4)
for i,point in ipairs(layout.pads) do same(point,fixture.upload_pads_enu_m[i]); assert(L.contains(layout,point)) end
assert(#layout.panels==3 and #fixture.check_panels==3)
for i,panel in ipairs(layout.panels) do
    local p=fixture.check_panels[i]
    assert(panel.id==p.id and panel.rise==p.height_above_road_m)
    same(panel.point,p.center_top_enu_m)
end
assert(#fixture.lane_probes==16)
for _,probe in ipairs(fixture.lane_probes) do
    assert(L.contains(layout,probe.point_enu_m)==probe.in_lane,probe.id)
end
layout.pads[1][1]=0
same(L.read().pads[1],fixture.upload_pads_enu_m[1])
print('GSA_MTA_RAIN_ORIGINAL_LAYOUT_PASS 16')
local crop_stream=assert(io.open(crop_file,'rb'))
local crop=assert(GSA.codec.decode(assert(crop_stream:read('*a'))))
assert(crop_stream:close())
assert(crop.suite=='hist-08-original-office-crop/0.1.0' and crop.mission==fixture.mission)
local lo,hi,road,tolerance=L.office_bounds(layout)
same(lo,crop.bounds_east_north_m[1]); same(hi,crop.bounds_east_north_m[2])
assert(road==crop.road_up_m and tolerance==crop.elevation_tolerance_m and #crop.probes==12)
for _,probe in ipairs(crop.probes) do
    assert(L.contains(layout,probe.point_enu_m)==probe.in_lane,probe.id)
    assert(L.office_contains(layout,probe.point_enu_m)==probe.in_office_crop,probe.id)
end
print('GSA_MTA_RAIN_ORIGINAL_OFFICE_CROP_PASS 12')
local stations_stream=assert(io.open(stations_file,'rb'))
local stations=assert(GSA.codec.decode(assert(stations_stream:read('*a'))))
assert(stations_stream:close())
assert(stations.suite=='hist-08-original-range-stations/0.1.0' and stations.mission==fixture.mission
    and stations.corridor==fixture.area and stations.nearest_tie=='even')
assert(layout.station_spacing==stations.station_spacing_m and layout.station_north_offset==stations.north_offset_m
    and layout.station_up==stations.station_up_m and L.station_last(layout)==stations.station_ids_inclusive[2])
assert(#stations.anchors==4 and #stations.probes==12)
for _,anchor in ipairs(stations.anchors) do same(assert(L.station_origin(layout,anchor.id)),anchor.enu_m) end
for _,probe in ipairs(stations.probes) do assert(L.station_at_east(layout,probe.east_m)==probe.station,probe.east_m) end
for _,id in ipairs({-1,31,1.5,'2'}) do assert(L.station_origin(layout,id)==nil) end
print('GSA_MTA_RAIN_ORIGINAL_STATIONS_PASS 12')



local guest,other,nonplayer = {},{},{}
local lines,handler = {},nil
function isElement(v) return v==guest or v==other or v==nonplayer end
function getElementType(v) return v==nonplayer and 'vehicle' or 'player' end
function outputChatBox(message,player)
    assert(player==guest and #message<=256)
    lines[#lines+1]=message
end
function addCommandHandler(name,fn) assert(name=='gsarainpractice' and not handler); handler=fn end
function getPlayerAccount() error('reference must not access account state') end
function getTime() error('reference must not read the MTA clock') end
function getElementPosition() error('reference must not read live positions') end
function getPedOccupiedVehicle() error('reference must not access a vehicle') end
GSA.rain_recipe={review=function() error('reading the site must not process an upload') end}
dofile(root..'/server/rain_practice.lua')
local function run(n,...)
    lines={}
    handler(guest,'gsarainpractice',...)
    assert(#lines==n)
    return table.concat(lines,'\n')
end
local function has(a,b) assert(a:find(b,1,true),a) end
handler(false,'gsarainpractice','layout'); handler(nonplayer,'gsarainpractice','layout')
assert(#lines==0)
local overview=run(3,'layout')
has(overview,'300 m nominal avenue'); has(overview,'316 m long by 4 m wide'); has(overview,'98 < U < 103')
has(overview,'not MTA map positions')
local pads=run(4,'layout','pads')
has(pads,'pad 1 | E 501342 / N 7400836 / U 100'); has(pads,'pad 4 | E 501658')
local panels=run(3,'layout','checks')
has(panels,'99.69 m | 4 cm above road'); has(panels,'99.73 m | 8 cm above road'); has(panels,'99.77 m | 12 cm above road')
local office=run(3,'layout','office')
has(office,'E 501350 to 501650; N 7400834 to 7400838')
has(office,'within 0.40 m of the 99.65 m road'); has(office,'8 m approaches')
has(office,'pads 2 and 3'); has(office,'no upload was reviewed')
assert(run(3,'layout','office')==office)
print('GSA_MTA_RAIN_ORIGINAL_OFFICE_CROP_PRACTICE_PASS')
local counter=run(3,'layout','stations')
has(counter,'origins 0–30: every 10 m from E 501350 to 501650')
has(counter,'N 7400839.8 / U 100 m')
has(counter,'E 501355 uses 0, E 501365 uses 2')
has(counter,'not MTA navigation or upload pads')
assert(run(3,'layout','stations')==counter)
print('GSA_MTA_RAIN_ORIGINAL_STATIONS_PRACTICE_PASS')
has(run(1,'layout','bad'),'layout [pads|checks|office|stations|ranges|replay|density|accuracy|field|closeout|offload|pending|cumulative|recovery]')
has(run(1,'layout','pads','extra'),'[off|on]')
assert(run(3,'layout')==overview)
print('GSA_MTA_RAIN_ORIGINAL_LAYOUT_PRACTICE_PASS')
