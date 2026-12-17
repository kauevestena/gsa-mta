-- Original HIST-07 quality gates, composed for a prepared Office snapshot.
-- This is not custody verification, storage, payout, or a player command.
GSA = GSA or {}
local V = {}
GSA.viaduct_prepared_office = V
local grid = assert(GSA.viaduct_underside_grid)
local panels = assert(GSA.viaduct_underside_review)
local form = assert(GSA.viaduct_height_form)
local science = assert(GSA.port_works_review)
local invalid = 'invalid_viaduct_prepared_office'

local function dense(list)
    if type(list) ~= 'table' then return false end
    for key in pairs(list) do
        if type(key) ~= 'number' or key < 1 or key > #list or key % 1 ~= 0 then return false end
    end
    for i = 1, #list do
        if list[i] == nil then return false end
    end
    return true
end

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

-- The caller provides the batch IDs from the protected upload, its
-- reconstructed sample rows, and already bound form controls. Unoffloaded
-- rows must not reach this function. Never treat caller metadata as storage.
function V.review(input, controls, submissions)
    if type(input) ~= 'table' or not dense(input.batch_ids) or not dense(input.samples)
            or type(controls) ~= 'table' or type(submissions) ~= 'table' then return nil, invalid end
    for _, id in ipairs(input.batch_ids) do
        if type(id) ~= 'string' or id == '' then return nil, invalid end
    end
    local eligible = {}
    for _, point in ipairs(input.samples) do
        if type(point) ~= 'table' or not finite(point.east) or not finite(point.north)
                or not finite(point.up) or type(point.spurious_rain) ~= 'boolean' then return nil, invalid end
        -- The original query/window and rain flag apply BEFORE deduplication.
        if not point.spurious_rain and grid.cell_at({point.east, point.north, point.up}) ~= nil then
            eligible[#eligible+1] = point
        end
    end
    local distinct = science.unique_office_samples(eligible)
    if not distinct then return nil, invalid end
    local rows = {}
    for _, point in ipairs(distinct) do
        rows[#rows+1] = {position_enu_m={point.east, point.north, point.up}}
    end
    local density = assert(grid.evaluate_prepared(rows))
    -- Relative checks use original distinct IDs, not these unique keys.
    local vertical = assert(panels.office_panels(eligible))
    local heights = form.evaluate(controls, submissions)
    local cloud = density.coverage_pass and density.density_pass
        and vertical.absolute == 'passed' and vertical.relative == 'passed'
    -- The original format predicate is simply an available submitted batch ID.
    local format = #input.batch_ids > 0
    local sections, listed = {}, {}
    if not cloud then
        -- Sparse cells are already ordered south row then north, west to
        -- east in each. Keep the original first sighting of each 20 m span.
        for _,cell in ipairs(density.sparse_cells) do
            local start = math.floor(cell.east_index * 2 / 20) * 20
            if not listed[start] then
                sections[#sections+1] = {start_m=start,end_m=start+20}
                listed[start] = true
            end
        end
    end
    return {grid=density, panels=vertical, heights=heights, cloud_passed=cloud,
        recollection_sections=sections, format_valid=format,
        all_checks_pass=cloud and heights.height_gate_passed and format}
end
