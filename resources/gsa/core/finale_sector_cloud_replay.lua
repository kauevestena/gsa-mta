-- Original ordinary finale cloud metrics over prepared scientific observations.
-- This seam does not read protected batches, wire gameplay or settle rewards.
GSA = GSA or {}
local F = {}
GSA.finale_sector_cloud_replay = F

F.max_step=256

local function report(grid,planes,raw_count,unique_count)
    local reasons = {}
    if not grid.coverage_pass then reasons['cq.failure.lidar_coverage'] = true end
    if not grid.density_pass then reasons['cq.failure.lidar_mean_density'] = true end
    for _, cell in ipairs(grid.sparse_cells) do reasons[cell.reason] = true end
    for _, reason in pairs(planes.recollect) do reasons[reason] = true end
    local sorted_reasons = {}
    for reason in pairs(reasons) do sorted_reasons[#sorted_reasons+1] = reason end
    table.sort(sorted_reasons)
    return {raw_count=raw_count, unique_count=unique_count, grid=grid, planes=planes,
        passes=grid.coverage_pass and grid.density_pass and planes.passes, reasons=sorted_reasons}
end

-- The caller owns a detached, ordered selection of prepared rows. Do
-- the same classification and patch sums a bounded slice at a time.
function F.begin(footprint,refs,prepared)
    local G=GSA.finale_sector_cloud_grid
    local grid=G.grid(footprint,2)
    local admit=GSA.finale_sector_cloud_unique.selector()
    local planes=GSA.finale_sector_cloud_planes.accumulator(refs)
    local bins,count,next_row,closed,total={},0,1,false,#prepared
    return {
        step=function(limit)
            if closed then return 'closed' end
            if type(limit)~='number' or limit<1 or limit>F.max_step or limit%1~=0 then
                return 'invalid_budget'
            end
            local last=math.min(total,next_row+limit-1)
            local spent=last-next_row+1
            for id=next_row,last do
                local row=prepared[id]
                if admit(row) then
                    count=count+1
                    local p=row.position_enu_m
                    local i,j=G.cell_at(grid,p)
                    if i then
                        local bin=j*grid.east.cells+i+1
                        bins[bin]=(bins[bin] or 0)+1
                    end
                    planes.add(p)
                end
            end
            next_row=last+1
            if next_row<=total then return 'progress',nil,spent end
            closed=true
            local fit=G.summarize_bins(grid,bins,count>0,20,.9)
            return 'complete',report(fit,planes.finish(),total,count),spent
        end,
    }
end

function F.evaluate(footprint,refs,prepared)
    local runner=F.begin(footprint,refs,prepared)
    while true do
        local event,result=runner.step(F.max_step)
        if event=='complete' then return result end
    end
end

function F.begin_sector(sector_id, prepared)
    local G = GSA.finale_sector_geometry
    local anchors = assert(G.anchors(sector_id),'unknown finale sector')
    local north, half = anchors.start[2], anchors.view_half_width_m
    local footprint = {anchors.start[1],north-half,anchors.finish[1],north+half}
    return F.begin(footprint,G.cloud_check_patches(sector_id),prepared)
end

function F.review(sector_id,prepared)
    local runner=F.begin_sector(sector_id,prepared)
    while true do
        local event,result=runner.step(F.max_step)
        if event=='complete' then return result end
    end
end
