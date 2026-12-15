-- Synthetic HIST-06 office-binding witness only. This is not loaded by the MTA resource.
-- Private snapshots carry already-georeferenced, independently qualified synthetic samples.
local resource = assert(arg[1])
for _, name in ipairs({'tunnel_custody', 'tunnel_coverage', 'tunnel_vertical'}) do
    dofile(resource .. '/core/' .. name .. '.lua')
end
local Custody, Coverage, Vertical = GSA.tunnel_custody, GSA.tunnel_coverage, GSA.tunnel_vertical

-- Pinned original PortTunnelSurvey.cs:16-40 and LidarCorridorQuality.cs:15-18,31-46.
local west, east, north, floor = 500680, 500880, 7401820, 99.575
local half_width, cell_size, elevation_window, plate_half_width = 2, 2, 0.40, 0.8
local plate_east, plate_height = {west+30, west+100, west+170}, {floor+.04, floor+.08, floor+.12}
local width_count, east_count = 2 * half_width / cell_size, (east - west) / cell_size

local function as_set(values)
    local set = {}
    for _, value in ipairs(values) do set[value] = true end
    return set
end

local function synthetic_review(private_snapshot)
    local custody = Custody.evaluate(private_snapshot)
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
    for _, batch in ipairs(private_snapshot.artifacts) do
        if batch_ids[batch.id] then
            for _, slice in ipairs(batch.lidar_slices) do
                if ticks[slice.tick] and slice.tunnel_ranges == true and slice.rack_calibrated == true then
                    for _, p in ipairs(slice.samples) do
                        assert(not seen[p.id], 'synthetic inputs must have distinct qualified sample IDs')
                        seen[p.id] = true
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

    local coverage, vertical = Coverage.evaluate('tunnel_road', cells, counts), Vertical.evaluate(residuals)
    return {reviewed = true, custody = custody, coverage = coverage, vertical = vertical,
        passed = custody.format_valid and custody.portal_stops_passed and coverage.coverage_passed
            and coverage.density_passed and vertical.absolute_passed and vertical.relative_passed}
end

local function private_fixture(bias)
    local lhs, rhs, next_id = {}, {}, 0
    local function sample(target, e, n, h)
        next_id = next_id+1
        target[#target+1] = {id = next_id, east = e, north = n, up = h}
    end
    for e = 0, east_count - 1 do
        local target = e < east_count/2 and lhs or rhs
        for i = 1, 20 do
            sample(target, west+e*cell_size+i*.08, north-1.5, floor)
            sample(target, west+e*cell_size+i*.08, north+1.5, floor)
        end
    end
    for p = 1, 3 do
        for i = 1, 5 do
            sample(p == 1 and lhs or rhs, plate_east[p]-.5+i*.1, north+.2, plate_height[p]+bias[p])
        end
    end

    local function slice(tick, portal, points)
        return {tick = tick, tunnel_ranges = true, rack_calibrated = true, zupt_portal = portal, samples = points}
    end
    return {machine_protected_batch_ids = {'west','east'}, manifest_batch_ids = {'west','east'},
        artifacts = {
            {id = 'west', contract = 'HIST-06', stage = 'protected',
                lidar_slices = {slice(10,0,{}), slice(11,nil,lhs)}},
            {id = 'east', contract = 'HIST-06', stage = 'protected',
                lidar_slices = {slice(20,1,{}), slice(21,nil,rhs)}}
        }}
end

local accepted = private_fixture({0,0,0})
local good = synthetic_review(accepted)
assert(good.reviewed and good.passed and #good.custody.distinct_zupt_portals == 2
    and good.coverage.coverage_fraction == 1 and good.coverage.mean_density_pts_per_m2 > 5)
assert(#accepted.artifacts[1].lidar_slices[1].samples == 0 and #accepted.artifacts[2].lidar_slices[1].samples == 0)

local pending = private_fixture({0,0,0})
-- Leave both genuine tags inside the accepted view, but move the excellent east samples into a pending batch.
pending.artifacts[1].lidar_slices[3] = pending.artifacts[2].lidar_slices[1]
table.remove(pending.artifacts[2].lidar_slices, 1)
pending.artifacts[2].stage = 'offloading'
local blocked = synthetic_review(pending)
assert(blocked.reviewed and blocked.custody.portal_stops_passed and not blocked.passed
    and not blocked.coverage.coverage_passed and not blocked.vertical.absolute_passed)

local stale = private_fixture({0,0,0})
stale.artifacts[2].lidar_slices[2].samples = {}
-- Valid old numbers and an old office result with exactly the same batch/tick IDs are not input.
stale.previous_review, stale.coverage, stale.vertical = good, good.coverage, good.vertical
local fresh = synthetic_review(stale)
assert(fresh.custody.portal_stops_passed and not fresh.passed and fresh.coverage.coverage_fraction == .5
    and fresh.coverage.recollection_areas['tunnel_road:c_99_0'])
assert(table.concat(fresh.custody.protected_lidar_batch_ids, ',') == table.concat(good.custody.protected_lidar_batch_ids, ',')
    and table.concat(fresh.custody.eligible_slice_ticks, ',') == table.concat(good.custody.eligible_slice_ticks, ','))

local repeated = private_fixture({0,0,0})
repeated.artifacts[2].lidar_slices[1].zupt_portal = 0
local repeat_result = synthetic_review(repeated)
assert(repeat_result.coverage.coverage_passed and repeat_result.vertical.absolute_passed
    and repeat_result.custody.format_valid and not repeat_result.custody.portal_stops_passed and not repeat_result.passed)

local absolute = synthetic_review(private_fixture({.21,.21,.21}))
assert(not absolute.vertical.absolute_passed and absolute.vertical.relative_passed and not absolute.passed)
local relative = synthetic_review(private_fixture({0,.11,0}))
assert(relative.vertical.absolute_passed and not relative.vertical.relative_passed and not relative.passed)

local no_batch = synthetic_review({machine_protected_batch_ids = {}, manifest_batch_ids = {}, artifacts = {}})
assert(not no_batch.reviewed and no_batch.passed == nil and no_batch.custody.format_valid == nil)
local ineligible = private_fixture({0,0,0})
for _, batch in ipairs(ineligible.artifacts) do
    for _, slice in ipairs(batch.lidar_slices) do slice.rack_calibrated = false end
end
local no_format = synthetic_review(ineligible)
assert(no_format.reviewed and no_format.passed == false and no_format.custody.format_valid == false)

print('PASS HIST-06 office binding: same-view protected split, zero-point portal tags, pending and stale rejection, independent vertical gates')
