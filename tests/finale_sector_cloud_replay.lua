local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
for _, name in ipairs({'codec','finale_sector_geometry','finale_sector_cloud_unique',
    'finale_sector_cloud_planes','finale_sector_cloud_grid','finale_sector_cloud_replay'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J, F = GSA.codec, GSA.finale_sector_cloud_replay

local function read(path)
    local f = assert(io.open(path,'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local source, target = read(inputs), read(expected)
local west,south,z = source.origin_enu_m[1],source.origin_enu_m[2],source.origin_enu_m[3]
local north = south+source.ordinary_box_size_m[2]
local footprint = {west,south,west+source.ordinary_box_size_m[1],north}
local refs = {}
for i, chainage in ipairs(source.check_chainages_m) do
    refs[i] = {id='test_'..i,center_enu_m={west+chainage,(south+north)/2,z},normal_enu={0,0,1},
        half_width_m=(north-south)/2}
end
assert(source.cell_side_m == 2 and source.target_density_per_m2 == 20
    and source.min_cell_coverage == .9 and source.check_rmse_m == .05)
for _, case in ipairs(source.cases) do
    local omit, extra = {}, {}
    for _, pair in ipairs(case.omit_cells or {}) do omit[pair[1]..'_'..pair[2]] = true end
    for _, triplet in ipairs(case.add_counts or {}) do extra[triplet[1]..'_'..triplet[2]] = triplet[3] end
    local shift = case.up_offset_by_east_column or {}
    local samples = {}
    for j=0,1 do
        for i=0,31 do
            local key = i..'_'..j
            local count = (omit[key] and 0 or source.counts_by_south_then_north[j+1])+(extra[key] or 0)
            for n=0,count-1 do
                local id = #samples+1
                samples[id] = {sample_id=tostring(id), physical_timestamp_seconds=id/1000, return_number=1,
                    position_enu_m={west+i*2+.25+n*.001,south+j*2+.25,z+(shift[tostring(i)] or 0)}}
            end
        end
    end
    for i=1,case.append_id_duplicates or 0 do samples[#samples+1] = samples[i] end
    for i=1,case.append_spatial_duplicates or 0 do
        local row = samples[i]
        samples[#samples+1] = {sample_id=tostring(#samples+1),physical_timestamp_seconds=row.physical_timestamp_seconds,
            position_enu_m=row.position_enu_m,return_number=row.return_number}
    end
    local got, want = F.evaluate(footprint,refs,samples),assert(target[case.id])
    for _,budget in ipairs({19,127,F.max_step}) do
        local worker=F.begin(footprint,refs,samples)
        assert(worker.step(0)=='invalid_budget' and worker.step(F.max_step+1)=='invalid_budget')
        local complete,spent=0,0
        while true do
            local phase,result,cost=worker.step(budget)
            assert(cost>=0 and cost<=budget)
            spent=spent+cost
            if phase=='complete' then
                assert(J.encode(result)==J.encode(got) and worker.step(budget)=='closed')
                complete=complete+1
                break
            end
            assert(phase=='progress')
        end
        assert(complete==1 and spent==#samples)
    end
    assert(got.raw_count == want[1] and got.unique_count == want[2] and got.grid.covered_cells == want[3],
        case.id..' counts')
    assert(math.abs(got.grid.mean_density-want[4]) < 1e-12 and got.grid.coverage_pass == want[5]
        and got.grid.density_pass == want[6] and got.passes == want[8],case.id..' verdict')
    for i, patch in ipairs(got.planes.patches) do
        local exp = want[7][i]
        assert(patch.sample_count == exp[1] and patch.passed == exp[3],case.id..' patch verdict')
        assert((exp[2] == J.null and patch.rmse_m == nil)
            or (type(exp[2]) == 'number' and patch.rmse_m and math.abs(exp[2]-patch.rmse_m) < 1e-12),
            case.id..' patch RMSE')
    end
    assert(#got.planes.patches == 2 and J.encode(got.reasons) == J.encode(want[9]),case.id..' reasons')
end

-- The authored non-flat Serra remains the ordinary cloud path here.
local sector_id = 'final_sector_serra'
local authored = GSA.finale_sector_geometry.cloud_check_patches(sector_id)
local points = {}
for i, patch in ipairs(authored) do
    points[i] = {sample_id=tostring(i),physical_timestamp_seconds=i,return_number=1,
        position_enu_m=patch.center_enu_m}
end
local result = F.review(sector_id,points)
assert(result.planes.passes and result.grid.total_cells == 64 and result.grid.point_count == 2 and not result.passes)
assert(result.planes.patches[1].id == authored[1].id and result.planes.patches[2].id == authored[2].id)
print('GSA_MTA_FINALE_CLOUD_REPLAY_PASS four composed traces and authored Serra patch IDs')

print('GSA_MTA_FINALE_CLOUD_STEP_PASS original reports at 19, 127 and 256 observations per turn')
