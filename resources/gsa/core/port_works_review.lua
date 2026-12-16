-- Original HIST-10 Office conjunction on prepared evidence only.
GSA = GSA or {}
local W = {}
GSA.port_works_review = W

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
