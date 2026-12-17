local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root..'/core/codec.lua')
dofile(root..'/core/finale_sector_cloud_grid.lua')
local J, F = GSA.codec, GSA.finale_sector_cloud_grid

local function read(path)
    local f = assert(io.open(path,'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local source, target = read(inputs), read(expected)
local footprint, size = source.footprint_enu_m, source.cell_m
local grid = F.grid(footprint,size)
for n, position in ipairs(source.edge_samples_enu_m) do
    local i,j = F.cell_at(grid,position)
    local want = target.edge_sample_cells[n]
    if want == J.null then
        assert(i == nil and j == nil,'outside sample '..n)
    else
        assert(i == want[1] and j == want[2],'boundary sample '..n)
    end
end
assert(#source.cases == 4)
for _, case in ipairs(source.cases) do
    local want = assert(target.cases[case.id])
    local counts = {}
    for key, r in ipairs(case.count_overrides_east_north_count) do
        counts[r[1]..'_'..r[2]] = r[3]
    end
    local observations = {{position_enu_m={footprint[3]+.01,footprint[4],20}}}
    for j=0,1 do
        for i=0,31 do
            local count = counts[i..'_'..j]
            if count == nil then count = case.default_counts_south_north[j+1] end
            for n=1,count do
                -- Distinct in-cell samples; one unrelated point just outside above.
                observations[#observations+1] = {
                    position_enu_m={footprint[1]+i*size+n*.001,footprint[2]+j*size+.125,20}}
            end
        end
    end
    local out = F.evaluate(grid, observations, source.min_density_per_m2, source.min_coverage)
    assert(out.area_m2 == target.area_m2 and out.total_cells == target.total_cells,case.id)
    assert(out.point_count == want[1] and out.covered_cells == want[2] and math.abs(out.mean_density-want[3]) < 1e-12,case.id)
    assert(out.coverage_pass == want[4] and out.density_pass == want[5],case.id)
    assert(#out.sparse_cells == #want[6],case.id)
    for n, cell in ipairs(out.sparse_cells) do
        assert(cell.east_index..'_'..cell.north_index == want[6][n],case.id..' sparse cell '..n)
        assert(cell.reason == 'cq.failure.lidar_density',case.id)
    end
end
print('GSA_MTA_FINALE_CLOUD_GRID_PASS eight boundaries and four coverage/density traces')
