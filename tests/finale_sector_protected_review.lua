local root = assert(arg[1])
for _, name in ipairs({'codec','finale_sector_geometry','finale_sector_office_preparation',
        'finale_sector_strip_support','finale_sector_pavement_fit','finale_sector_pavement_qc',
        'finale_sector_pavement_replay','finale_sector_cloud_unique','finale_sector_cloud_grid',
        'finale_sector_cloud_planes','finale_sector_cloud_replay','finale_sector_review'}) do
    dofile(root .. '/core/' .. name .. '.lua')
end
local J, O, G = GSA.codec, GSA.finale_sector_office_preparation, GSA.finale_sector_geometry
local id, port = 'final_sector_old_center', 'final_sector_port'
local a = G.anchors(id)
local west, north = a.start[1], a.start[2]

local function witness(mode,sector)
    sector=sector or id
    local anchor=G.anchors(sector)
    local west,north=anchor.start[1],anchor.start[2]
    local other=sector==port and id or port
    local rows, slices = {}, {}
    for station=0,63 do
        local repeats = (mode == 'no_road_check' and (station == 47 or station == 48)) and 0
            or ((mode == 'no_road_check' and station == 0) and 3 or 1)
        for repeat_pass=1,repeats do
            for n, offset in ipairs({-1, -.08, .08, 1}) do
                for j=1,({20,8,12,10})[n] do
                    local e, nn = west+station+.20+j*.019+repeat_pass*.0001,north+offset
                    local seq = #rows+1
                    rows[seq] = {sample_id=tostring(seq),physical_timestamp_seconds=seq/1000,return_number=1,
                        synthetic_rain=false,position_enu_m={e,nn,G.surface_up(sector,e,nn)}}
                end
            end
        end
        if mode ~= 'no_centre_camera' or (station ~= 7 and station ~= 18 and station ~= 40 and station ~= 55) then
            slices[#slices+1] = {rack_needs_calibration=false,samples={},pavement_frame={
                chainage_m=station+.25,strip_index=0,lens_obstruction=0,occluded=false,rut_mm=0}}
        end
    end
    assert(#rows == 3200)
    -- A repeat in the same section does not buy cloud density. It remains
    -- a distinct incoming row for original pavement fitting.
    rows[#rows+1] = rows[5]
    local e, nn = west+48.5,north
    local p = G.surface_up(sector,e,nn)
    rows[#rows+1] = {sample_id='9001',physical_timestamp_seconds=10,return_number=1,
        synthetic_rain=true,position_enu_m={e,nn,p}}
    rows[#rows+1] = {sample_id='9002',physical_timestamp_seconds=11,return_number=1,
        synthetic_rain=false,position_enu_m={e,nn,p+.401}}
    slices[#slices+1] = {rack_needs_calibration=false,samples=rows}
    return {{sector=other,slices=slices},{sector=sector,slices=slices}}
end

for _, witness_key in ipairs({'all_pass','no_road_check','no_centre_camera'}) do
    local protected = witness(witness_key)
    local before = J.encode(protected)
    local result = O.review_sector(protected,id)
    assert(J.encode(protected) == before, 'sector review changed protected records')
    assert(result.cloud.raw_count == 3201 and result.cloud.unique_count == 3200
        and result.cloud.grid.mean_density == 20 and result.cloud.grid.coverage_pass)
    assert(result.cloud.passes == (witness_key ~= 'no_road_check'), witness_key .. ': cloud gate')
    assert(result.pavement.pavement.passes == (witness_key ~= 'no_centre_camera'), witness_key .. ': pavement gate')
    assert(result.uploaded and result.passes == (witness_key == 'all_pass'), witness_key .. ': combined gate')
    assert(result.pavement.measurements[id..'_strip_0_st_000'].lidar_count == (witness_key == 'no_road_check' and 151 or 51))
    if witness_key == 'no_road_check' then
        assert(result.cloud.planes.patches[2].sample_count == 0 and result.cloud.planes.patches[2].rmse_m == nil)
    end
end
local missing = O.review_sector({{sector=port,slices=witness('all_pass')[1].slices}}, id)
assert(not missing.uploaded and not missing.passes)
print('GSA_MTA_FINALE_PROTECTED_SECTOR_REVIEW_PASS separate cloud and pavement decisions')

for _,name in ipairs({'all_pass','no_road_check','no_centre_camera','missing_upload'}) do
    local data=name=='missing_upload' and {{sector=port,slices=witness('all_pass')[1].slices}} or witness(name)
    local before=J.encode(data)
    local expected=J.encode(O.review_sector(data,id))
    for _,budget in ipairs({29,128,256}) do
        local current,calls=true,0
        local worker=assert(O.begin_sector(data,id,function() calls=calls+1;return current end))
        assert(worker.step(0)=='invalid_budget' and worker.step(O.max_step+1)=='invalid_budget')
        local transitions={}
        while true do
            local phase,partial,stage=worker.step(budget)
            if phase=='complete' then
                assert(J.encode(partial)==expected and worker.step(budget)=='closed')
                break
            end
            assert(phase=='progress' and partial==nil)
            transitions[stage]=true
        end
        assert(calls>=5 and transitions.cloud and transitions.pavement)
    end
    assert(J.encode(data)==before,'incremental review changed protected observations')
end
for _,stale in ipairs({'selection','cloud','pavement'}) do
    local current=true
    local worker=assert(O.begin_sector(witness('all_pass'),id,function() return current end))
    for _=1,1000 do
        local phase,partial,stage=worker.step(29)
        assert(phase=='progress' and partial==nil)
        if stage==stale then break end
    end
    current=false
    local phase,report=worker.step(29)
    assert(phase=='selection_changed' and report==nil and worker.step(29)=='closed')
end
assert(not O.begin_sector(witness('all_pass'),id,function() return false end))
print('GSA_MTA_FINALE_OFFICE_SECTOR_WORKER_PASS exact independent checks and stale selection discarded')


-- Actual protected replay results, not synthetic metric-row inputs.
-- Missing check samples are unbounded failures, not the same as
-- insufficient pavement observations. The original first-limit/tie
-- selection applies to each scientific row, never a city average.
local F=GSA.finale_sector_review
local sectors=G.sector_ids()
local function review_all(modes)
    local reports={}
    for i,sector in ipairs(sectors) do
        local batches=modes[i]=='missing_upload' and {} or witness(modes[i] or 'all_pass',sector)
        reports[i]={sector=sector,review=O.review_sector(batches,sector)}
    end
    return reports
end
local reports=review_all({'all_pass','missing_upload','no_road_check','missing_upload'})
local before=J.encode(reports)
local selected=assert(F.protected_scientific_metrics(reports))
assert(#selected==8 and selected[1].name=='lidar_coverage'
    and selected[1].sector_id==sectors[2] and selected[1].value==0 and not selected[1].passed)
assert(selected[2].name=='lidar_density_points_per_m2' and selected[2].sector_id==sectors[2])
assert(selected[3].name=='plane_to_plane_rmse_m' and selected[3].sector_id==sectors[2]
    and selected[3].status=='failed' and selected[3].unbounded==true and selected[3].value==nil)
assert(selected[4].name=='pavement_coverage' and selected[4].sector_id==sectors[2])
for i=5,8 do
    assert(selected[i].sector_id==sectors[2] and selected[i].status=='insufficient_data'
        and selected[i].value==nil and selected[i].unbounded==nil)
end
assert(J.encode(reports)==before and J.encode(selected):find('unbounded',1,true))
selected[1].value=99
assert(F.protected_scientific_metrics(reports)[1].value==0)
local with_gap=review_all({'no_road_check','all_pass','all_pass','all_pass'})
local metrics=assert(F.protected_scientific_metrics(with_gap))
assert(metrics[3].sector_id==sectors[1] and metrics[3].unbounded==true)
local all_ready=review_all({'all_pass','all_pass','all_pass','all_pass'})
local a=assert(F.protected_scientific_metrics(all_ready))
assert(a[2].sector_id==sectors[1] and a[2].value==20 and a[2].passed)
assert(a[3].unbounded==nil and type(a[3].value)=='number')
local swapped={reports[2],reports[1],reports[3],reports[4]}
assert(not F.protected_scientific_metrics(swapped))
assert(not F.protected_scientific_metrics({reports[1],reports[2],reports[3]}))
reports[2].review.cloud.planes.patches[1].passed=true
assert(not F.protected_scientific_metrics(reports))
print('GSA_MTA_FINALE_PROTECTED_SCIENTIFIC_METRICS_PASS 7')
