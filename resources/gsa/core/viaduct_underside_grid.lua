-- Original HIST-07 prepared cloud-grid review; not capture or delivery.
GSA = GSA or {}
local V = {}
GSA.viaduct_underside_grid = V

-- Reuse the identical half-open rectangular assignment and density gates.
local rectangular = assert(GSA.finale_sector_cloud_grid)
local grid = rectangular.grid({500630, 7401198, 500730, 7401202}, 2)
local min_up, max_up = 105.6-.4, 105.6+.4

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function valid_position(position)
    return type(position) == 'table'
        and finite(position[1]) and finite(position[2]) and finite(position[3])
end

function V.cell_at(position)
    if not valid_position(position) or position[3] < min_up or position[3] > max_up then return nil end
    return rectangular.cell_at(grid, position)
end

-- Caller provides finite georeferenced, non-spurious and already distinct
-- observations in Office custody. Do not use this helper to infer custody,
-- panel evidence, a valid height form, or a passing delivery.
function V.evaluate_prepared(unique_rows)
    if type(unique_rows) ~= 'table' then return nil, 'invalid_viaduct_grid_observations' end
    local n, selected = #unique_rows, {}
    for k in pairs(unique_rows) do
        if not finite(k) or k ~= math.floor(k) or k < 1 or k > n then
            return nil, 'invalid_viaduct_grid_observations'
        end
    end
    for i=1,n do
        local row = unique_rows[i]
        if type(row) ~= 'table' or not valid_position(row.position_enu_m) then
            return nil, 'invalid_viaduct_grid_observations'
        end
        if V.cell_at(row.position_enu_m) ~= nil then selected[#selected+1] = row end
    end
    return rectangular.evaluate(grid, selected, 5, .90)
end

-- Bounded density-only intake for an already ordered protected reply.
-- The caller must finish checking custody/EOF before finalizing this
-- tentative accumulator. Check panels still need independent sample IDs.
function V.density_accumulator()
    local distinct=assert(GSA.port_works_review).office_deduper()
    local bins, any, closed={},false,false
    local invalid='invalid_viaduct_grid_observations'
    return {
        add=function(p)
            if closed then return nil,invalid end
            if type(p)~='table' or not finite(p.east) or not finite(p.north)
                    or not finite(p.up) or type(p.spurious_rain)~='boolean' then
                closed=true
                return nil,invalid
            end
            if p.spurious_rain then return false end
            local i,j=V.cell_at({p.east,p.north,p.up})
            if not i then return false end
            local accepted=distinct(p)
            if accepted==nil then closed=true; return nil,invalid end
            if not accepted then return false end
            local key=j*grid.east.cells+i+1
            bins[key]=(bins[key] or 0)+1
            any=true
            return true
        end,
        finish=function()
            if closed then return nil,invalid end
            closed=true
            return rectangular.summarize_bins(grid,bins,any,5,.90)
        end
    }
end

-- Sparse cells already follow the original south-to-north raster order.
-- Return each 20 m span only once and never after a passing cloud.
function V.recollection_sections(sparse_cells, cloud_passed)
    local sections, listed = {}, {}
    if not cloud_passed then
        for _,cell in ipairs(sparse_cells) do
            local start = math.floor(cell.east_index * 2 / 20) * 20
            if not listed[start] then
                sections[#sections+1] = {start_m=start,end_m=start+20}
                listed[start] = true
            end
        end
    end
    return sections
end
