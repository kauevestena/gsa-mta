local root,file=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/bus_lane.lua')
local f=assert(io.open(file,'rb'))
local fixture=assert(GSA.codec.decode(f:read('*a')))
f:close()
assert(fixture.suite=='hist-05-original-layout/0.1.0')
assert(fixture.area=='port_waterfront_bus_corridor' and fixture.mission=='HIST-05')
local B=GSA.bus_lane
local layout=B.reference_layout()
local function same(a,b)
    assert(#a==3 and #b==3)
    for i=1,3 do assert(a[i]==b[i]) end
end
assert(layout.lane_half_width_m==fixture.lane_half_width_m and #layout.legs==2 and #fixture.legs_enu_m==2)
for i,leg in ipairs(layout.legs) do
    local other=fixture.legs_enu_m[i]
    assert(leg.id==other.id)
    same(leg.start,other.start); same(leg.finish,other['end'])
end
assert(#layout.stop_signs==6 and #fixture.stop_signs==6)
for i,stop in ipairs(layout.stop_signs) do
    local other=fixture.stop_signs[i]
    assert(stop.id==other.id and stop.region==other.region)
    same(stop.center_enu_m,other.center_enu_m)
    assert(not B.contains(stop.center_enu_m))
end
assert(#fixture.horizontal_probes==12)
for _,probe in ipairs(fixture.horizontal_probes) do
    assert(B.contains(probe.point_enu_m)==probe.in_lane,probe.id)
end
layout.legs[1].start[1]=0; layout.stop_signs[1].center_enu_m[1]=0
local reopened=B.reference_layout()
same(reopened.legs[1].start,fixture.legs_enu_m[1].start)
same(reopened.stop_signs[1].center_enu_m,fixture.stop_signs[1].center_enu_m)
print('GSA_MTA_BUS_ORIGINAL_LAYOUT_PASS 12')
