-- Original ordinary finale cloud metrics over prepared scientific observations.
-- This seam does not read protected batches, wire gameplay or settle rewards.
GSA = GSA or {}
local F = {}
GSA.finale_sector_cloud_replay = F

function F.evaluate(footprint, refs, prepared)
    local selected = GSA.finale_sector_cloud_unique.select(prepared)
    local G = GSA.finale_sector_cloud_grid
    local grid = G.evaluate(G.grid(footprint,2),selected.kept,20,.9)
    local points = {}
    for i, row in ipairs(selected.kept) do points[i] = row.position_enu_m end
    local planes = GSA.finale_sector_cloud_planes.review_patches(refs,points)
    local reasons = {}
    if not grid.coverage_pass then reasons['cq.failure.lidar_coverage'] = true end
    if not grid.density_pass then reasons['cq.failure.lidar_mean_density'] = true end
    for _, cell in ipairs(grid.sparse_cells) do reasons[cell.reason] = true end
    for _, reason in pairs(planes.recollect) do reasons[reason] = true end
    local sorted_reasons = {}
    for reason in pairs(reasons) do sorted_reasons[#sorted_reasons+1] = reason end
    table.sort(sorted_reasons)
    return {raw_count=selected.raw_count, unique_count=selected.unique_count, grid=grid, planes=planes,
        passes=grid.coverage_pass and grid.density_pass and planes.passes, reasons=sorted_reasons}
end

function F.review(sector_id, prepared)
    local G = GSA.finale_sector_geometry
    local anchors = assert(G.anchors(sector_id),'unknown finale sector')
    local north, half = anchors.start[2], anchors.view_half_width_m
    local footprint = {anchors.start[1],north-half,anchors.finish[1],north+half}
    return F.evaluate(footprint,G.cloud_check_patches(sector_id),prepared)
end
