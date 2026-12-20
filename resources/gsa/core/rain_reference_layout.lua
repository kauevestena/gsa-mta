-- Source: original GSA HIST-08. These fictional ENU values do not place an MTA route.
GSA.rain_reference_layout = {}
local L = GSA.rain_reference_layout

function L.read()
    -- Fresh tables: a caller cannot change another player's reference.
    return {
        centerline={{501350,7400836,99.65},{501650,7400836,99.65}},
        extension=8, half_width=2, open_up={98,103}, road_width=13.5, office_up_tolerance=0.40,
        pads={{501342,7400836,100},{501450,7400836,100},{501550,7400836,100},{501658,7400836,100}},
        panels={
            {id='RainCheckPanel0',point={501400,7400836,99.69},rise=0.04},
            {id='RainCheckPanel1',point={501500,7400836,99.73},rise=0.08},
            {id='RainCheckPanel2',point={501600,7400836,99.77},rise=0.12}
        }
    }
end

function L.contains(data,point)
    local west,east=data.centerline[1],data.centerline[2]
    return point[1]>=west[1]-data.extension and point[1]<=east[1]+data.extension
        and math.abs(point[2]-west[2])<=data.half_width
        and point[3]>data.open_up[1] and point[3]<data.open_up[2]
end

-- Office support for this original reference only, not MTA mission acceptance.
function L.office_bounds(data)
    local west,east=data.centerline[1],data.centerline[2]
    return {west[1],west[2]-data.half_width},{east[1],east[2]+data.half_width},west[3],data.office_up_tolerance
end

function L.office_contains(data,point)
    local lo,hi,road,tolerance=L.office_bounds(data)
    return point[1]>=lo[1] and point[1]<=hi[1] and point[2]>=lo[2] and point[2]<=hi[2]
        and math.abs(point[3]-road)<=tolerance
end
