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

local function valid_inputs(batch_ids, controls, submissions)
    if not dense(batch_ids) or type(controls) ~= 'table' or type(submissions) ~= 'table' then return false end
    for _, id in ipairs(batch_ids) do
        if type(id) ~= 'string' or id == '' then return false end
    end
    return true
end

local function assemble(density, vertical, batch_ids, controls, submissions)
    local heights = form.evaluate(controls, submissions)
    local cloud = density.coverage_pass and density.density_pass
        and vertical.absolute == 'passed' and vertical.relative == 'passed'
    -- The original format predicate is simply an available submitted batch ID.
    local format = #batch_ids > 0
    return {grid=density, panels=vertical, heights=heights, cloud_passed=cloud,
        recollection_sections=grid.recollection_sections(density.sparse_cells,cloud), format_valid=format,
        all_checks_pass=cloud and heights.height_gate_passed and format}
end

-- The caller provides the batch IDs from the protected upload, its
-- reconstructed sample rows, and already bound form controls. Unoffloaded
-- rows must not reach this function. Never treat caller metadata as storage.
function V.review(input, controls, submissions)
    if type(input) ~= 'table' or not dense(input.samples)
            or not valid_inputs(input.batch_ids, controls, submissions) then return nil, invalid end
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
    return assemble(density, vertical, input.batch_ids, controls, submissions)
end

-- Each result remains tentative until its caller verifies the final protected
-- view, complete EOF and current assignment. No storage or writes occur here.
function V.accumulator()
    local density, vertical = grid.density_accumulator(), panels.panel_accumulator()
    local closed = false
    return {
        add=function(point)
            if closed then return nil, invalid end
            if type(point) ~= 'table' or not finite(point.east) or not finite(point.north)
                    or not finite(point.up) or type(point.spurious_rain) ~= 'boolean' then
                closed = true
                return nil, invalid
            end
            if point.spurious_rain or grid.cell_at({point.east, point.north, point.up}) == nil then
                return false
            end
            if density.add(point) == nil or vertical.add(point) == nil then
                closed = true
                return nil, invalid
            end
            return true
        end,
        finish=function(batch_ids, controls, submissions)
            if closed then return nil, invalid end
            closed = true
            if not valid_inputs(batch_ids, controls, submissions) then return nil, invalid end
            return assemble(assert(density.finish()), assert(vertical.finish()), batch_ids, controls, submissions)
        end
    }
end
