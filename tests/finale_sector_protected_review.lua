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

local function witness(mode)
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
                        synthetic_rain=false,position_enu_m={e,nn,G.surface_up(id,e,nn)}}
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
    local p = G.surface_up(id,e,nn)
    rows[#rows+1] = {sample_id='9001',physical_timestamp_seconds=10,return_number=1,
        synthetic_rain=true,position_enu_m={e,nn,p}}
    rows[#rows+1] = {sample_id='9002',physical_timestamp_seconds=11,return_number=1,
        synthetic_rain=false,position_enu_m={e,nn,p+.401}}
    slices[#slices+1] = {rack_needs_calibration=false,samples=rows}
    return {{sector=port,slices=slices},{sector=id,slices=slices}}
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
