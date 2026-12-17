-- Ordinary finale rectangular footprint, after preparation and identity selection.
-- No settlement or playable mission hook.
GSA = GSA or {}
local F = {}
GSA.finale_sector_cloud_grid = F
local eps = 1e-12

local function axis(lo, hi, step)
    local cells = math.ceil((hi-lo)/step)
    local bounds = {}
    for i=1,cells do
        bounds[i] = math.min(hi,lo+(i-1)*step)
    end
    bounds[cells+1] = hi
    return {bounds=bounds,cells=cells}
end

local function index_at(axis_grid, value)
    local b, n = axis_grid.bounds, axis_grid.cells
    if value < b[1] or value > b[n+1] then return nil end
    local l, h = 1, n
    while l < h do
        local mid = math.floor((l+h+1)/2)
        if b[mid] <= value then l = mid else h = mid-1 end
    end
    return l
end

function F.grid(footprint, cell_size)
    local west, south, east, north = footprint[1], footprint[2], footprint[3], footprint[4]
    assert(east > west and north > south and cell_size > 0, 'expected nonempty finale footprint')
    return {east=axis(west,east,cell_size),north=axis(south,north,cell_size)}
end

function F.cell_at(grid, position)
    local i = index_at(grid.east,position[1])
    local j = index_at(grid.north,position[2])
    if i and j then return i-1,j-1 end
    return nil
end

function F.evaluate(grid, unique_rows, target_density, min_coverage)
    local east, north = grid.east, grid.north
    local bins = {}
    for _, row in ipairs(unique_rows) do
        local i,j = F.cell_at(grid,row.position_enu_m)
        if i then
            local key = j*east.cells+i+1
            bins[key] = (bins[key] or 0)+1
        end
    end
    return F.summarize_bins(grid,bins,#unique_rows>0,target_density,min_coverage)
end

-- Reuse the exact raster order and thresholds for bounded point intake.
function F.summarize_bins(grid,bins,had_rows,target_density,min_coverage)
    local east,north=grid.east,grid.north
    local area_m2, point_count, covered = 0, 0, 0
    local sparse_cells = {}
    for j=1,north.cells do
        for i=1,east.cells do
            local area = (east.bounds[i+1]-east.bounds[i])*(north.bounds[j+1]-north.bounds[j])
            local count = bins[(j-1)*east.cells+i] or 0
            area_m2 = area_m2+area
            point_count = point_count+count
            if count > 0 and count/area+eps >= target_density then
                covered = covered+1
            else
                sparse_cells[#sparse_cells+1] = {east_index=i-1,north_index=j-1,reason='cq.failure.lidar_density'}
            end
        end
    end
    local total_cells = east.cells*north.cells
    local coverage, density = covered/total_cells, point_count/area_m2
    return {area_m2=area_m2, point_count=point_count, total_cells=total_cells, covered_cells=covered,
        coverage=coverage, mean_density=density, coverage_pass=had_rows and coverage+eps >= min_coverage,
        density_pass=had_rows and density+eps >= target_density, sparse_cells=sparse_cells}
end
