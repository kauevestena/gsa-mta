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

-- Read only batches already committed by custody. A pending batch is not
-- eligible for this API. A batch with two matching slices is still one upload.
-- Original predicate: CityPortWorksSurvey.ProcessWorksDelivery, lines 88–102.
function W.field_upload_count(protected_batches)
    if type(protected_batches) ~= 'table' then return nil, 'invalid_protected_batches' end
    local qualifying = 0
    local seen = {}
    local batch_count = 0
    for index, batch in pairs(protected_batches) do
        if not count(index) or index == 0 or index > #protected_batches
                or type(batch) ~= 'table' or type(batch.id) ~= 'string' or batch.id == ''
                or seen[batch.id] or type(batch.slices) ~= 'table'
                or (batch.field_pad ~= nil and batch.field_pad ~= 0 and batch.field_pad ~= 1) then
            return nil, 'invalid_protected_batches'
        end
        seen[batch.id] = true
        batch_count = batch_count + 1
        local calibrated = false
        local slice_count = 0
        for slice_index, slice in pairs(batch.slices) do
            if not count(slice_index) or slice_index == 0 or slice_index > #batch.slices
                    or type(slice) ~= 'table' or type(slice.rack_calibrated) ~= 'boolean'
                    or (slice.ranges_corridor ~= nil and type(slice.ranges_corridor) ~= 'string') then
                return nil, 'invalid_protected_batches'
            end
            slice_count = slice_count + 1
            calibrated = calibrated or (slice.rack_calibrated and slice.ranges_corridor == area_id)
        end
        if slice_count ~= #batch.slices then return nil, 'invalid_protected_batches' end
        if batch.field_pad ~= nil and calibrated then qualifying = qualifying + 1 end
    end
    if batch_count ~= #protected_batches then return nil, 'invalid_protected_batches' end
    return qualifying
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
