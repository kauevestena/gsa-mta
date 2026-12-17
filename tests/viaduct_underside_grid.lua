local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/finale_sector_cloud_grid.lua')
dofile(resource .. '/core/viaduct_underside_grid.lua')
local J, V = GSA.codec, GSA.viaduct_underside_grid

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local value = J.decode(assert(file:read('*a')))
    assert(file:close())
    return value
end

local data, truth = read(inputs), read(expected)
assert(data.suite == 'hist-07-underside-grid/0.1.0' and truth.suite == data.suite)
local function cell_eq(want, i, j)
    return (type(want) == 'table' and want[1] == i and want[2] == j)
        or (type(want) ~= 'table' and i == nil and j == nil)
end
for n, p in ipairs(data.edge_samples_enu_m) do
    assert(cell_eq(truth.edge_cells[n], V.cell_at(p)), 'edge ' .. n)
end
local function expand(c)
    local rows, counts = {}, {}
    for k=1,100 do counts[k] = k <= c.first_n_cells_at_20 and 20 or 0 end
    counts[1] = counts[1]+c.extra_in_first_cell
    for _, v in ipairs(c.overrides or {}) do counts[v[2]*50+v[1]+1] = v[3] end
    for k, n in ipairs(counts) do
        local i, j = (k-1)%50, math.floor((k-1)/50)
        for index=1,n do
            rows[#rows+1] = {id=#rows+1, position_enu_m={500631+2*i,7401199+2*j,105.6-index*0.0001}}
        end
    end
    return rows
end
for _, c in ipairs(data.cases) do
    local rows, want = expand(c), assert(truth.cases[c.id])
    local before = J.encode(rows)
    local out = assert(V.evaluate_prepared(rows))
    assert(out.area_m2 == truth.area_m2 and out.total_cells == truth.total_cells, c.id)
    assert(out.point_count == want.count and out.covered_cells == want.covered, c.id)
    assert(out.mean_density == want.mean_density, c.id)
    assert(out.coverage_pass == want.coverage_passed and out.density_pass == want.density_passed, c.id)
    local first, last = out.sparse_cells[1], out.sparse_cells[#out.sparse_cells]
    assert(cell_eq(want.first_gap, first.east_index, first.north_index), c.id)
    assert(cell_eq(want.last_gap, last.east_index, last.north_index), c.id)
    assert(#out.sparse_cells == truth.total_cells - want.covered and J.encode(rows) == before, c.id)
end
assert(select(2, V.evaluate_prepared({{position_enu_m={500631,7401199,math.huge}}})) == 'invalid_viaduct_grid_observations')
local bad = assert(V.evaluate_prepared({{position_enu_m={500631,7401199,105.1}}}))
assert(bad.point_count == 0 and not bad.coverage_pass and not bad.density_pass)
print('GSA_MTA_VIADUCT_UNDERSIDE_GRID_PASS 4 prepared cases, no delivery')
