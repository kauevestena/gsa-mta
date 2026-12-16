-- Synthetic qualified points exercise the server-loaded HIST-06 review.
-- Private snapshots carry already-georeferenced, independently qualified synthetic samples.
local resource = assert(arg[1])
for _, name in ipairs({'tunnel_custody', 'tunnel_coverage', 'tunnel_vertical', 'tunnel_office'}) do
    dofile(resource .. '/core/' .. name .. '.lua')
end
local review = GSA.tunnel_office.review

-- Pinned original PortTunnelSurvey.cs:16-40 and LidarCorridorQuality.cs:15-18,31-46.
local west, east, north, floor = 500680, 500880, 7401820, 99.575
local cell_size = 2
local plate_east, plate_height = {west+30, west+100, west+170}, {floor+.04, floor+.08, floor+.12}
local east_count = (east - west) / cell_size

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
local good = review(accepted)
assert(good.reviewed and good.passes_checks and #good.custody.distinct_zupt_portals == 2
    and good.coverage.coverage_fraction == 1 and good.coverage.mean_density_pts_per_m2 > 5)
assert(#good.recollection_sections == 0)
assert(#accepted.artifacts[1].lidar_slices[1].samples == 0 and #accepted.artifacts[2].lidar_slices[1].samples == 0)

-- A sparse cell below the permitted loss does not show a failed-delivery hint.
local tolerated = private_fixture({0,0,0})
table.remove(tolerated.artifacts[1].lidar_slices[2].samples, 1)
local passed_with_gap = review(tolerated)
assert(passed_with_gap.passes_checks and passed_with_gap.coverage.recollection_areas['tunnel_road:c_0_0']
    and #passed_with_gap.recollection_sections == 0)

local pending = private_fixture({0,0,0})
-- Leave both genuine tags inside the accepted view, but move the excellent east samples into a pending batch.
pending.artifacts[1].lidar_slices[3] = pending.artifacts[2].lidar_slices[1]
table.remove(pending.artifacts[2].lidar_slices, 1)
pending.artifacts[2].stage = 'offloading'
local blocked = review(pending)
assert(blocked.reviewed and blocked.custody.portal_stops_passed and not blocked.passes_checks
    and not blocked.coverage.coverage_passed and not blocked.vertical.absolute_passed)

local stale = private_fixture({0,0,0})
stale.artifacts[2].lidar_slices[2].samples = {}
-- Valid old numbers and an old office result with exactly the same batch/tick IDs are not input.
stale.previous_review, stale.coverage, stale.vertical = good, good.coverage, good.vertical
local fresh = review(stale)
assert(fresh.custody.portal_stops_passed and not fresh.passes_checks and fresh.coverage.coverage_fraction == .5
    and fresh.coverage.recollection_areas['tunnel_road:c_99_0'])
assert(table.concat(fresh.custody.protected_lidar_batch_ids, ',') == table.concat(good.custody.protected_lidar_batch_ids, ',')
    and table.concat(fresh.custody.eligible_slice_ticks, ',') == table.concat(good.custody.eligible_slice_ticks, ','))

-- Same coverage and density, different places to resurvey. Include the
-- 20 m boundaries, and require one hint for all sparse cells in each section.
local function missing_end(west_gap)
    local snapshot = private_fixture({0,0,0})
    local slice = snapshot.artifacts[west_gap and 1 or 2].lidar_slices[2]
    local keep = {}
    for _, point in ipairs(slice.samples) do
        if west_gap and point.east >= west+40 or not west_gap and point.east < east-40 then
            keep[#keep + 1] = point
        end
    end
    slice.samples = keep
    return review(snapshot)
end
local west_gap, east_gap = missing_end(true), missing_end(false)
assert(west_gap.coverage.coverage_fraction == .8 and east_gap.coverage.coverage_fraction == .8
    and west_gap.coverage.mean_density_pts_per_m2 == east_gap.coverage.mean_density_pts_per_m2)
local function ranges(report, first)
    assert(report.reviewed and not report.passes_checks and #report.recollection_sections == 2)
    for index, section in ipairs(report.recollection_sections) do
        assert(section.start_m == first+(index-1)*20 and section.end_m == first+index*20)
    end
end
ranges(west_gap, 0)
ranges(east_gap, 160)
print('GSA_MTA_TUNNEL_RECOLLECTION_SECTIONS_PASS')

local repeated = private_fixture({0,0,0})
repeated.artifacts[2].lidar_slices[1].zupt_portal = 0
local repeat_result = review(repeated)
assert(repeat_result.coverage.coverage_passed and repeat_result.vertical.absolute_passed
    and repeat_result.custody.format_valid and not repeat_result.custody.portal_stops_passed
    and not repeat_result.passes_checks and #repeat_result.recollection_sections == 0)

local absolute = review(private_fixture({.21,.21,.21}))
assert(not absolute.vertical.absolute_passed and absolute.vertical.relative_passed and not absolute.passes_checks)
local relative = review(private_fixture({0,.11,0}))
assert(relative.vertical.absolute_passed and not relative.vertical.relative_passed and not relative.passes_checks)

local no_batch = review({machine_protected_batch_ids = {}, manifest_batch_ids = {}, artifacts = {}})
assert(not no_batch.reviewed and no_batch.passes_checks == nil and no_batch.custody.format_valid == nil
    and no_batch.recollection_sections == nil)
local ineligible = private_fixture({0,0,0})
for _, batch in ipairs(ineligible.artifacts) do
    for _, slice in ipairs(batch.lidar_slices) do slice.rack_calibrated = false end
end
local no_format = review(ineligible)
assert(no_format.reviewed and no_format.passes_checks == false and no_format.custody.format_valid == false)

local duplicate = private_fixture({0,0,0})
local points = duplicate.artifacts[1].lidar_slices[2].samples
points[2].id = points[1].id
local valid_duplicate = pcall(review, duplicate)
assert(not valid_duplicate, 'a qualified duplicate cannot inflate density or coverage')
local invalid = private_fixture({0,0,0})
invalid.artifacts[1].lidar_slices[2].samples[1].east = math.huge
local valid_infinite = pcall(review, invalid)
assert(not valid_infinite, 'nonfinite ENU must not qualify a report')

print('PASS HIST-06 office binding: same-view protected split, zero-point portal tags, pending and stale rejection, independent vertical gates')
