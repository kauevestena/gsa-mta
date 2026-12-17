local resource, range_path, height_path = assert(arg[1]), assert(arg[2]), assert(arg[3])
for _, file in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range',
    'viaduct_lidar_slice','viaduct_ordered_points','viaduct_height_form','port_works_review','finale_sector_cloud_grid',
    'viaduct_underside_grid','viaduct_prepared_office','viaduct_recorded_office'}) do
    dofile(resource..'/core/'..file..'.lua')
end
local Office, J = GSA.viaduct_recorded_office, GSA.codec
local function read(path)
    local f=assert(io.open(path,'rb'))
    local result=J.decode(f:read('*a'))
    assert(f:close())
    return result
end
local ranges, height = read(range_path), read(height_path)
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
local function artifact(id, stage, contract, slices)
    return {id=id,stage=stage,contract=contract,lidar_slices=slices}
end
local view={contract='HIST-07',machine_protected_batch_ids={'a','b','old','metadata-only'},artifacts={
    artifact('a','protected','HIST-07',baseline),
    artifact('b','pending','HIST-07',last_cell),
    artifact('old','protected','HIST-06',last_cell),
    artifact('no-receipt','protected','HIST-07',last_cell),
    artifact('metadata-only','protected','HIST-07',{}),
}}
local function review(mode)
    return assert(Office.review(view,height.published_controls,forms[mode or 'correct']))
end
local incomplete=review()
assert(incomplete.reviewed and J.encode(incomplete.batch_ids)=='["a"]')
assert(incomplete.checks.grid.point_count==1980 and not incomplete.checks.grid.coverage_pass
    and not incomplete.checks.grid.density_pass and not incomplete.checks.all_checks_pass)
view.artifacts[2].stage='protected'
local before=J.encode(view)
local ready=review()
assert(ready.reviewed and J.encode(ready.batch_ids)=='["a","b"]')
assert(ready.checks.grid.point_count==2000 and ready.checks.grid.coverage_pass and ready.checks.grid.density_pass
    and ready.checks.panels.absolute=='passed' and ready.checks.panels.relative=='passed'
    and ready.checks.heights.height_gate_passed and ready.checks.all_checks_pass)
assert(J.encode(view)==before,'changed submitted measurements')
local swapped=review('one-control-swapped')
assert(swapped.checks.cloud_passed and not swapped.checks.all_checks_pass)

-- The decoded protected coordinator has already validated corridor bytes;
-- keep the rain and uncalibrated witnesses, but not the other-corridor slice.
local a={}
for _,s in ipairs(baseline) do if s~=wrong then a[#a+1]=s end end
local decoded={assignment_id='port-viaduct',revision=4,batches={
    {id='a',slices=a},{id='b',slices=last_cell}},return_count=#a+#last_cell}
local function run(source, form, budget, stale_at)
    local n=0
    local worker=assert(Office.begin_protected(source,height.published_controls,form,function(id,revision)
        return id=='port-viaduct' and revision==4 and (not stale_at or n<stale_at)
    end))
    assert(worker.step(129)=='invalid_budget')
    while n<10000 do
        n=n+1
        local state, receipt=worker.step(budget)
        if state~='progress' then
            assert(worker.step(budget)=='closed')
            return state,receipt,n
        end
        assert(receipt==nil, 'a partial review escaped before EOF')
    end
    error('bounded Office review did not finish')
end
for _,max_step in ipairs({1,17,128}) do
    local state,report=run(decoded,forms.correct,max_step)
    assert(state=='complete' and J.encode(report)==J.encode(ready))
    state,report=run(decoded,forms['one-control-swapped'],max_step)
    assert(state=='complete' and J.encode(report)==J.encode(swapped))
end
local only_a={assignment_id=decoded.assignment_id,revision=4,batches={{id='a',slices=a}},return_count=#a}
local state,report=run(only_a,forms.correct,128)
assert(state=='complete' and J.encode(report)==J.encode(incomplete))
local broken=J.decode(J.encode(decoded))
broken.return_count=broken.return_count+1
state,report=run(broken,forms.correct,128)
assert(state=='invalid' and report==nil)
state,report=run(decoded,forms.correct,17,140)
assert(state=='stale' and report==nil)
state,report=run({assignment_id=decoded.assignment_id,revision=4,batches={},return_count=0},forms.correct,2)
assert(state=='complete' and report.reviewed==false and report.checks==nil and #report.batch_ids==0)
local checks=0
local eof=assert(Office.begin_protected({assignment_id=decoded.assignment_id,revision=4,batches={},return_count=0},
    height.published_controls,forms.correct,function()
        checks=checks+1
        -- Ordered reader checked entry and EOF; fail the publication check.
        return checks < 3
    end))
state,report=eof.step(128)
assert(state=='stale' and report==nil and checks==3 and eof.step(128)=='closed')
print('GSA_MTA_VIADUCT_OFFICE_EOF_PASS')
view.machine_protected_batch_ids={'metadata-only'}
assert(review().reviewed==false and review().checks==nil)
view.machine_protected_batch_ids={'a','a'}
assert(not Office.review(view,height.published_controls,forms.correct))
view.machine_protected_batch_ids={'a'}
baseline[1].mount.time_offset_s=.01
assert(not Office.review(view,height.published_controls,forms.correct))
print('GSA_MTA_VIADUCT_RECORDED_OFFICE_PASS 1980 pending vs 2000 protected, no settlement')
