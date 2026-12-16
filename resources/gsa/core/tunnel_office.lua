-- Compose the original HIST-06 office checks from one inspected protected view.
-- Each eligible slice carries already-qualified, georeferenced ENU samples.
-- Upstream capture, calibrated pose reconstruction and custody inspection are
-- separate. This helper does not offer the mission, persist data, or settle it.
GSA = GSA or {}
local Office = {}
GSA.tunnel_office = Office

-- Pinned original PortTunnelSurvey.cs:16-40 and LidarCorridorQuality.cs:15-18,31-46.
local west, east, north, floor = 500680, 500880, 7401820, 99.575
local half_width, cell_size, elevation_window, plate_half_width = 2, 2, 0.40, 0.8
local plate_east, plate_height = {west+30, west+100, west+170}, {floor+.04, floor+.08, floor+.12}
local width_count, east_count = 2 * half_width / cell_size, (east - west) / cell_size

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function as_set(values)
    local set = {}
    for _, value in ipairs(values) do set[value] = true end
    return set
end

function Office.review(protected_view)
    local custody = GSA.tunnel_custody.evaluate(protected_view)
    if custody.format_valid == nil then return {reviewed = false, custody = custody} end

    local cells, counts, residuals = {}, {}, {{}, {}, {}}
    for e = 0, east_count - 1 do
        for n = 0, width_count - 1 do
            counts[#counts + 1] = 0
            cells[#cells + 1] = {east_index = e, north_index = n, area_m2 = cell_size^2,
                center_enu_m = {west + (e + 0.5)*cell_size, north-half_width+(n+0.5)*cell_size, floor}}
        end
    end

    -- Resolve only the batch IDs and unique eligible ticks selected by custody in this same view.
    -- Per-slice samples never come from a second snapshot or an independently supplied metric.
    local batch_ids, ticks = as_set(custody.protected_lidar_batch_ids), as_set(custody.eligible_slice_ticks)
    local seen = {}
    for _, batch in ipairs(protected_view.artifacts) do
        if batch_ids[batch.id] then
            for _, slice in ipairs(batch.lidar_slices) do
                if ticks[slice.tick] and slice.tunnel_ranges == true and slice.rack_calibrated == true then
                    for _, p in ipairs(slice.samples) do
                        local id = p.id
                        local valid_id = (type(id) == 'string' and #id > 0) or
                            (type(id) == 'number' and id >= 0 and id % 1 == 0)
                        assert(valid_id and not seen[id], 'expected unique qualified sample IDs')
                        assert(finite(p.east) and finite(p.north) and finite(p.up), 'expected finite qualified ENU')
                        seen[id] = true
                        if p.east >= west and p.east <= east and math.abs(p.north-north) <= half_width
                            and math.abs(p.up-floor) <= elevation_window then
                            -- Internal grid edges go to the next cell; the outermost edge is inclusive.
                            local e = math.min(east_count-1, math.floor((p.east-west)/cell_size))
                            local n = math.min(width_count-1, math.floor((p.north-(north-half_width))/cell_size))
                            local i = e*width_count+n+1
                            counts[i] = counts[i] + 1
                            for plate = 1, 3 do
                                if math.abs(p.east-plate_east[plate]) <= plate_half_width
                                    and math.abs(p.north-north) <= plate_half_width then
                                    local r = residuals[plate]
                                    r[#r+1] = p.up-plate_height[plate]
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local coverage = GSA.tunnel_coverage.evaluate('tunnel_road', cells, counts)
    local vertical = GSA.tunnel_vertical.evaluate(residuals)
    return {reviewed = true, custody = custody, coverage = coverage, vertical = vertical,
        passes_checks = custody.format_valid and custody.portal_stops_passed and coverage.coverage_passed
            and coverage.density_passed and vertical.absolute_passed and vertical.relative_passed}
end
