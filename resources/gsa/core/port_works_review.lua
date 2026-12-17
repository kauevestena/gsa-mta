-- Original HIST-10 Office evidence and prepared review.
GSA = GSA or {}
local W = {}
GSA.port_works_review = W

local area_id = 'port_clandestine_perimeter'
local sides = {'south', 'east', 'north', 'west'}

local function count(value)
    return type(value) == 'number' and value >= 0 and value <= 1000000000 and value % 1 == 0
end

local function only_sides(value)
    if type(value) ~= 'table' or #value ~= #sides then return false end
    for index in pairs(value) do
        if not count(index) or index == 0 or index > #sides then return false end
    end
    return true
end

-- The caller supplies only LiDAR batches confirmed by custody and the
-- active contract. A batch with two matching slices is still one upload.
local function scan_protected(protected_batches, classify)
    if type(protected_batches) ~= 'table' then return nil, 'invalid_protected_batches' end
    local qualifying = 0
    local seen, ids = {}, {}
    for index in pairs(protected_batches) do
        if not count(index) or index == 0 or index > #protected_batches then
            return nil, 'invalid_protected_batches'
        end
    end
    for index = 1, #protected_batches do
        local batch = protected_batches[index]
        if type(batch) ~= 'table' or type(batch.id) ~= 'string' or batch.id == ''
                or seen[batch.id] or type(batch.slices) ~= 'table'
                or (batch.field_pad ~= nil and batch.field_pad ~= 0 and batch.field_pad ~= 1) then
            return nil, 'invalid_protected_batches'
        end
        seen[batch.id], ids[index] = true, batch.id
        local calibrated = false
        for slice_index in pairs(batch.slices) do
            if not count(slice_index) or slice_index == 0 or slice_index > #batch.slices then
                return nil, 'invalid_protected_batches'
            end
        end
        for slice_index = 1, #batch.slices do
            local slice = batch.slices[slice_index]
            if type(slice) ~= 'table' or type(slice.rack_calibrated) ~= 'boolean' then
                return nil, 'invalid_protected_batches'
            end
            local matching, reason = classify(slice)
            if matching == nil then return nil, reason end
            calibrated = calibrated or matching
        end
        if batch.field_pad ~= nil and calibrated then qualifying = qualifying + 1 end
    end
    return qualifying, ids
end

function W.field_upload_count(protected_batches)
    local qualifying, result = scan_protected(protected_batches, function(slice)
        if slice.ranges_corridor ~= nil and type(slice.ranges_corridor) ~= 'string' then
            return nil, 'invalid_protected_batches'
        end
        return slice.rack_calibrated and slice.ranges_corridor == area_id
    end)
    if qualifying == nil then return nil, result end
    return qualifying
end

-- Match the original Office input boundary: all protected batch IDs, only
-- calibrated local returns, and one upload per qualifying field-pad batch.
-- An Office-only batch can supply points but cannot satisfy the field gate.
-- This is not a storage API and does not perform geometric acceptance.
function W.collect_protected_returns(protected_batches)
    local replays = {}
    local qualifying, result = scan_protected(protected_batches, function(slice)
        local ranges = slice.worksite_ranges
        if ranges ~= nil and (type(ranges) ~= 'table' or type(ranges.corridor) ~= 'string') then
            return nil, 'invalid_protected_batches'
        end
        if not slice.rack_calibrated or not ranges or ranges.corridor ~= area_id then return false end
        local ok, replay = pcall(GSA.port_works_slice.reconstruct, slice)
        if not ok then return nil, 'invalid_worksite_slice' end
        replays[#replays + 1] = {tick = replay.tick, samples = replay.samples, order = #replays + 1}
        return true
    end)
    if qualifying == nil then return nil, result end
    table.sort(replays, function(a, b)
        if a.tick == b.tick then return a.order < b.order end
        return a.tick < b.tick
    end)
    local points = {}
    for _, replay in ipairs(replays) do
        for _, point in ipairs(replay.samples) do points[#points + 1] = point end
    end
    return {batch_ids = result, samples = points, qualifying_field_uploads = qualifying}
end

-- Original PortWorksQuality.Evaluate: inclusive scientific query, not
-- the driving lane or side strips. Keep projected coordinates in binary64.
local worksite_road_up = 99.575
local worksite_width = 2
local worksite_window = .4
-- The original compares a binary32 Intensity with .22f. With round-to-
-- nearest-even, a binary64 response exactly half way between 0x3e6147ad
-- and 0x3e6147ae rounds to the accepted even binary32 value (0x3e6147ae).
local minimum_unrounded_intensity = 0.219999991357326507568359375

local function finite(x)
    return type(x) == 'number' and x == x and x > -math.huge and x < math.huge
end

function W.office_samples(samples)
    if type(samples) ~= 'table' then return nil, 'invalid_worksite_samples' end
    for index in pairs(samples) do
        if not count(index) or index == 0 or index > #samples then return nil, 'invalid_worksite_samples' end
    end
    local selected = {}
    for i = 1, #samples do
        local point = samples[i]
        if type(point) ~= 'table' or not finite(point.east) or not finite(point.north)
                or not finite(point.up) or not finite(point.intensity) then
            return nil, 'invalid_worksite_samples'
        end
        if point.east >= 500220-worksite_width and point.east <= 500320+worksite_width
                and point.north >= 7401360-worksite_width and point.north <= 7401460+worksite_width
                and point.up >= worksite_road_up-worksite_window and point.up <= worksite_road_up+worksite_window
                and point.intensity >= minimum_unrounded_intensity then
            -- Unlike the tunnel's filter, this query has no rain-flag gate.
            selected[#selected + 1] = point
        end
    end
    return selected
end

function W.office_input(protected_batches)
    local input, reason = W.collect_protected_returns(protected_batches)
    if not input then return nil, reason end
    local selected
    selected, reason = W.office_samples(input.samples)
    if not selected then return nil, reason end
    input.samples = selected
    return input
end

function W.review(evidence)
    if type(evidence) ~= 'table' or type(evidence.base_cloud_passed) ~= 'boolean'
            or not count(evidence.qualifying_field_uploads) or not count(evidence.protected_batches)
            or not count(evidence.eligible_points) or not only_sides(evidence.covered)
            or not only_sides(evidence.total) then
        return nil, 'invalid_evidence'
    end
    local short = {}
    for i, side in ipairs(sides) do
        local covered, total = evidence.covered[i], evidence.total[i]
        if not count(covered) or not count(total) or total == 0 or covered > total then
            return nil, 'invalid_evidence'
        end
        if 10 * covered < 9 * total then short[#short + 1] = side end
    end
    local cloud = evidence.base_cloud_passed and #short == 0
    local field = evidence.qualifying_field_uploads > 0
    local valid = evidence.protected_batches > 0 and evidence.eligible_points > 0
    return {cloud_passed = cloud, field_upload_passed = field, format_valid = valid,
        delivery_passed = cloud and field and valid, short_sides = short}
end

-- Bridge reviewed cloud measurements to trusted storage evidence. This does
-- not calculate density/geometry; those measurements still come from Office.
function W.review_protected(cloud, protected_batches)
    if type(cloud) ~= 'table' then return nil, 'invalid_evidence' end
    local qualifying, reason = W.field_upload_count(protected_batches)
    if qualifying == nil then return nil, reason end
    return W.review({
        base_cloud_passed = cloud.base_cloud_passed,
        covered = cloud.covered,
        total = cloud.total,
        eligible_points = cloud.eligible_points,
        protected_batches = #protected_batches,
        qualifying_field_uploads = qualifying,
    })
end
