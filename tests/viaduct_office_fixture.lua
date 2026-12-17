-- Test-only polar samples assembled from two pinned shared fixtures.
function GSA.viaduct_office_fixture(ranges,height)
    assert(ranges.suite == 'hist-07-viaduct-range/0.1.0' and height.suite == 'hist-07-height-form/0.1.0')
    local forms={}
    for _,case in ipairs(height.cases) do forms[case.id]=case.submissions end
    local anchors=ranges.capture_cases
    local function antenna(v) return {origin=v[1],east=v[2],north=v[3],up=v[4]} end

    -- Synthetic polar measurements from independently published fixture poses.
    -- Apply inverse yaw, subtract saved mount lever, then undo its -90° pitch.
    -- This is not a captured drive or a sensor-distribution test.
    local serial=0
    local function shot(east,north,up,is_rain)
        serial=serial+1
        local anchor=anchors[east<500661 and 'second-half-tie-even'
            or east<500711 and 'upper-central-lane' or 'east-pad-clamps']
        local pos, yaw=anchor.solved.position_enu_m,anchor.solved.heading_rad
        local dx,dy=east-pos[1],north-pos[2]
        local sx=up-pos[3]-2
        local sy=-dx*math.sin(yaw)+dy*math.cos(yaw)+.1
        local sz=-(dx*math.cos(yaw)+dy*math.sin(yaw)-.2)
        local distance=math.sqrt(sx*sx+sy*sy+sz*sz)
        assert(distance>0 and distance<50)
        return {tick=serial,time_s=serial/60,profile_id='lidar-bench',rack_calibrated=true,
            viaduct_ranges={corridor='port_viaduct',station=anchor.observation.station,
                front=antenna(anchor.observation.front_m),rear=antenna(anchor.observation.rear_m)},
            pose={position_enu_m={0,0,90000}},
            mount={lever_arm_body_m={.2,-.1,2},sensor_to_body_xyzw={0,-math.sqrt(.5),0,math.sqrt(.5)},time_offset_s=0},
            returns={{azimuth_rad=math.atan2(sy,sx),elevation_rad=math.asin(sz/distance),
                range_m=distance,intensity=.5,total=1,number=1,rain=is_rain or false}}}
    end
    local baseline, last_cell = {}, {}
    for cell=0,89 do
        local e,n=500631+2*(cell%50),7401199+2*math.floor(cell/50)
        local rows=cell==89 and last_cell or baseline
        for _=1,(cell==0 and 205 or 20) do rows[#rows+1]=shot(e,n,105.6) end
    end
    for panel=1,3 do
        for _=1,5 do baseline[#baseline+1]=shot(500620+30*panel+.1,7401200.1,105.6-.04*(panel+1)) end
    end
    baseline[#baseline+1]=shot(500631,7401199,105.6,true)
    local wrong=shot(500631,7401199,105.6)
    wrong.viaduct_ranges.corridor='port_tunnel'
    baseline[#baseline+1]=wrong
    local uncalibrated=shot(500631,7401199,105.6)
    uncalibrated.rack_calibrated=false
    baseline[#baseline+1]=uncalibrated
    return forms,baseline,last_cell,wrong
end
