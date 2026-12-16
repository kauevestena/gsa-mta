-- Compose the original HIST-06 office checks from one inspected protected view.
-- The recorded entry point reconstructs only selected calibrated slices. The
-- qualified entry point remains available for the engine-independent fixtures.
-- Neither offers the mission, persists data, or settles it.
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

local function review(protected_view, recorded)
    local custody, slices = GSA.tunnel_custody.inspect_for_office(protected_view, recorded)
    if custody.format_valid == nil then return {reviewed = false, custody = custody} end

    local cells, counts, residuals = {}, {}, {{}, {}, {}}
    for e = 0, east_count - 1 do
        for n = 0, width_count - 1 do
            counts[#counts + 1] = 0
            cells[#cells + 1] = {east_index = e, north_index = n, area_m2 = cell_size^2,
                center_enu_m = {west + (e + 0.5)*cell_size, north-half_width+(n+0.5)*cell_size, floor}}
        end
    end

    -- Compute the cloud metrics from exactly the slices used for the receipt.
    local seen = {}
    for _, slice in ipairs(slices) do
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

    local coverage = GSA.tunnel_coverage.evaluate('tunnel_road', cells, counts)
    local vertical = GSA.tunnel_vertical.evaluate(residuals)
    return {reviewed = true, custody = custody, coverage = coverage, vertical = vertical,
        passes_checks = custody.format_valid and custody.portal_stops_passed and coverage.coverage_passed
            and coverage.density_passed and vertical.absolute_passed and vertical.relative_passed}
end

function Office.review(protected_view)
    return review(protected_view, false)
end

function Office.review_recorded(protected_view)
    return review(protected_view, true)
end
