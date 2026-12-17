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
dofile(resource..'/../../tests/viaduct_office_fixture.lua')
local forms,baseline,last_cell,wrong=GSA.viaduct_office_fixture(ranges,height)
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
