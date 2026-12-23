-- Prepared original Office examples; never read actual player custody.
local Office=GSA.tunnel_office
local Practice={}
GSA.tunnel_recollection_practice=Practice
-- Original PortTunnelSurvey.cs:16–29 and CityPortTunnel.cs:35–47:
-- road chainage is measured from road west edge, not the approach portal.
local west, north, floor = 500680, 7401820, 99.575
local ROAD_LENGTH=200

function Practice.example(mode)
    if mode~="west-gap" and mode~="east-gap" and mode~="repeat-west" then return nil end
    local left, right, next_id = {}, {}, 0
    local function point(list,e,n,h)
        next_id=next_id+1
        list[#list+1]={id=next_id,east=e,north=n,up=h}
    end
    for i=0,99 do
        if not (mode=='west-gap' and i<20 or mode=='east-gap' and i>=80) then
            local list=i<50 and left or right
            for j=1,25 do
                point(list,west+2*i+.07*j,north-1.5,floor)
                point(list,west+2*i+.07*j,north+1.5,floor)
            end
        end
    end
    for i, offset in ipairs({30,100,170}) do
        -- The open end cannot supply its own plate; don't synthesize a pass there.
        if not (mode=='west-gap' and i==1 or mode=='east-gap' and i==3) then
            for j=1,5 do
                point(i==1 and left or right,west+offset-.5+.1*j,north+.2,floor+.04*i)
            end
        end
    end
    local function batch(id,tick,portal,samples)
        return {id=id,contract='HIST-06',stage='protected',lidar_slices={
            {tick=tick,tunnel_ranges=true,rack_calibrated=true,zupt_portal=portal,samples={}},
            {tick=tick+1,tunnel_ranges=true,rack_calibrated=true,samples=samples},
        }}
    end
    return Office.review({machine_protected_batch_ids={'west','east'},manifest_batch_ids={'west','east'},
        artifacts={batch('west',10,0,left),batch('east',20,mode=='repeat-west' and 0 or 1,right)}})
end

-- Map reported road-relative sections to the aligned portal-relative
-- rehearsal frame. This is a reference translation only, not survey data.
function Practice.marker_offsets(report,layout)
    if type(report)~='table' or not report.reviewed or type(layout)~='table'
        or layout.span_m~=248 then return nil end
    local approach=(layout.span_m-ROAD_LENGTH)/2
    local result={}
    for _,section in ipairs(report.recollection_sections) do
        if section.start_m<0 or section.end_m>ROAD_LENGTH or section.end_m-section.start_m~=20 then return nil end
        result[#result+1]={road_start_m=section.start_m,road_end_m=section.end_m,
            portal_center_m=approach+(section.start_m+section.end_m)/2}
    end
    return result
end
