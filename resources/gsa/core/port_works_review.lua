-- Original HIST-10 Office evidence and shared prepared corridor panel review.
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

-- Original two metre cells, independent strips, no exclusion zones.
local strips = {
    {'south', 500220, 7401358, 500320, 7401362},
    {'east', 500318, 7401360, 500322, 7401460},
    {'north', 500220, 7401458, 500320, 7401462},
    {'west', 500218, 7401360, 500222, 7401460},
}
local max_exact_integer = 9007199254740991

local function rounded_key(x, scale)
    if not finite(x) then return nil end
    local scaled = x * scale
    if math.abs(scaled) > max_exact_integer then return nil end
    local low = math.floor(scaled)
    local half = scaled - low
    if half > .5 or (half == .5 and low % 2 ~= 0) then low = low + 1 end
    return low == 0 and 0 or low
end

-- This input order is supplied by the caller; the original octree traversal
-- itself is not an ordering contract. Consume an ID before testing its key.
function W.office_deduper()
    local ids, keys = {}, {}
    return function(p)
        if type(p) ~= 'table' or not finite(p.id) or p.id < 0 or p.id > max_exact_integer
                or p.id % 1 ~= 0 or not count(p.number) or p.number == 0 then
            return nil, 'invalid_worksite_samples'
        end
        local t, x = rounded_key(p.time_s, 1e9), rounded_key(p.east, 1e5)
        local y, z = rounded_key(p.north, 1e5), rounded_key(p.up, 1e5)
        if not (t and x and y and z) then return nil, 'invalid_worksite_samples' end
        if ids[p.id] then return false end
        ids[p.id] = true
        local key = string.format('%.0f:%.0f:%.0f:%.0f:%.0f', t, x, y, z, p.number)
        if keys[key] then return false end
        keys[key] = true
        return true
    end
end

function W.unique_office_samples(samples)
    if type(samples) ~= 'table' then return nil, 'invalid_worksite_samples' end
    for i in pairs(samples) do
        if not count(i) or i == 0 or i > #samples then return nil, 'invalid_worksite_samples' end
    end
    local distinct, result = W.office_deduper(), {}
    for i = 1, #samples do
        local admitted, reason = distinct(samples[i])
        if admitted == nil then return nil, reason end
        if admitted then result[#result + 1] = samples[i] end
    end
    return result
end

function W.office_density(samples)
    local selected, reason = W.unique_office_samples(samples)
    if not selected then return nil, reason end
    local occupied, covered_by_side, total_by_side = {}, {}, {}
    local total, covered, points = 0, 0, 0
    for side, strip in ipairs(strips) do
        local name, west, south, east, north = strip[1], strip[2], strip[3], strip[4], strip[5]
        local nx, ny = (east - west) / 2, (north - south) / 2
        local hits = {}
        for _, p in ipairs(selected) do
            if p.east >= west and p.east <= east and p.north >= south and p.north <= north then
                local x = math.min(nx - 1, math.floor((p.east - west) / 2))
                local y = math.min(ny - 1, math.floor((p.north - south) / 2))
                local key = string.format('%s:%d:%d', name, x, y)
                hits[key] = (hits[key] or 0) + 1
                points = points + 1
            end
        end
        local side_covered = 0
        for key, n in pairs(hits) do
            occupied[key] = n
            if n >= 20 then side_covered = side_covered + 1 end
        end
        covered_by_side[side], total_by_side[side] = side_covered, nx * ny
        covered, total = covered + side_covered, total + nx * ny
    end
    return {scientific_count=#selected, covered_cells=covered, total_cells=total,
        summed_cell_points=points, cells=occupied, covered_by_side=covered_by_side, total_by_side=total_by_side}
end

-- The original S/E/N/W reference panels share the road-centred Up window.
local panels = {
    {500270, 7401360, worksite_road_up+.04},
    {500320, 7401410, worksite_road_up+.08},
    {500270, 7401460, worksite_road_up+.12},
    {500220, 7401410, worksite_road_up+.06},
}

local function in_panel(p, ref, nominal_up, window)
    return p.east >= ref[1]-.8 and p.east <= ref[1]+.8
        and p.north >= ref[2]-.8 and p.north <= ref[2]+.8
        and p.up >= nominal_up-window and p.up <= nominal_up+window
end

local function finish_panel_heights(result, heights, panels)
    local sum2 = 0
    for i = 1, #panels-1 do
        if not heights[i] or not heights[i+1] then return result end
        local error = (heights[i+1]-heights[i]) - (panels[i+1][3]-panels[i][3])
        sum2, result.relative_pair_count = sum2+error*error, i
    end
    result.relative_rmse_m = math.sqrt(sum2/result.relative_pair_count)
    result.relative = result.relative_rmse_m <= .10+1e-12 and 'passed' or 'failed'
    return result
end

-- Already eligible Office points, in order. Do not feed the fully
-- deduplicated cloud to the relative calculation: it needs five IDs,
-- not five spatiotemporal keys, within each window.
local function review_panels(samples, panels, nominal_up, window)
    local unique, reason = W.unique_office_samples(samples)
    if not unique then return nil, reason end
    local heights = {}
    local result = {plane_counts={}, absolute='passed', relative='insufficient_data', relative_pair_count=0}
    for i, ref in ipairs(panels) do
        local count, sum2 = 0, 0
        for _, p in ipairs(unique) do
            if in_panel(p, ref, nominal_up, window) then
                local error = p.up - ref[3]
                count, sum2 = count+1, sum2+error*error
            end
        end
        result.plane_counts[i] = count
        if count == 0 or math.sqrt(sum2/count) > .20+1e-12 then result.absolute = 'failed' end
        local ids, n, sum = {}, 0, 0
        for _, p in ipairs(samples) do
            if in_panel(p, ref, nominal_up, window) and not ids[p.id] then
                ids[p.id], n, sum = true, n+1, sum+p.up
            end
        end
        if n >= 5 then heights[i] = sum/n end
    end
    return finish_panel_heights(result, heights, panels)
end

function W.office_panels(samples)
    return review_panels(samples, panels, worksite_road_up, worksite_window)
end

-- HIST-07 receives already eligible underside observations. The caller
-- still owns capture, the window query, custody and delivery. These are
-- independent check panels, not the player's V01–V03 height-form bindings.
local underside_up = 105.6
local viaduct_panels = {
    {500650, 7401200, underside_up-.08},
    {500680, 7401200, underside_up-.12},
    {500710, 7401200, underside_up-.16},
}

GSA.viaduct_underside_review = {}
function GSA.viaduct_underside_review.office_panels(samples)
    return review_panels(samples, viaduct_panels, underside_up, .4)
end

-- One eligible point at a time, in the protected view's established order.
-- The caller filters the rain/window and owns custody, EOF and publication.
function GSA.viaduct_underside_review.panel_accumulator()
    local distinct = W.office_deduper()
    local states, closed = {}, false
    for i = 1, #viaduct_panels do
        states[i] = {count=0, squared=0, n=0, sum=0, ids={}}
    end
    local invalid = 'invalid_worksite_samples'
    return {
        add=function(p)
            if closed then return nil, invalid end
            local admitted = distinct(p)
            if admitted == nil then closed=true; return nil, invalid end
            for i, ref in ipairs(viaduct_panels) do
                if in_panel(p, ref, underside_up, .4) then
                    local st = states[i]
                    if admitted then
                        local error = p.up - ref[3]
                        st.count, st.squared = st.count+1, st.squared+error*error
                    end
                    -- Independent panel-local ID population, including an ID
                    -- whose rounded content was already retained elsewhere.
                    if not st.ids[p.id] then
                        st.ids[p.id], st.n, st.sum = true, st.n+1, st.sum+p.up
                    end
                end
            end
            return true
        end,
        finish=function()
            if closed then return nil, invalid end
            closed = true
            local result = {plane_counts={}, absolute='passed',
                relative='insufficient_data', relative_pair_count=0}
            local heights = {}
            for i, st in ipairs(states) do
                result.plane_counts[i] = st.count
                if st.count == 0 or math.sqrt(st.squared/st.count) > .20+1e-12 then
                    result.absolute = 'failed'
                end
                if st.n >= 5 then heights[i] = st.sum/st.n end
            end
            return finish_panel_heights(result, heights, viaduct_panels)
        end
    }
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
