-- Original HIST-11 per-sector conjunction on prepared Office evidence.
GSA = GSA or {}
local F = {}
GSA.finale_sector_review = F

local sectors = {
    {'final_sector_old_center', 'Old Center'}, {'final_sector_port', 'Port'},
    {'final_sector_waterfront', 'Waterfront'}, {'final_sector_serra', 'Serra'}
}

function F.review(protected, quality)
    local uploaded, by_id = {}, {}
    for _, batch in ipairs(protected) do
        if batch.lidar_slice_count > 0 then uploaded[batch.sector_id] = true end
    end
    for _, row in ipairs(quality) do by_id[row.id] = row end

    local result = {passed = false, uploaded_ids = {}, passed_ids = {}, sectors = {}}
    for _, sector in ipairs(sectors) do
        local id, name = sector[1], sector[2]
        local qc = by_id[id] or {}
        local reason
        if not uploaded[id] then
            reason = 'missing_upload'
        else
            result.uploaded_ids[#result.uploaded_ids+1] = id
            if qc.cloud_pass ~= true then
                reason = 'cloud_review'
            elseif qc.pavement_pass ~= true then
                reason = 'pavement_review'
            else
                result.passed_ids[#result.passed_ids+1] = id
                reason = 'complete'
            end
        end
        result.sectors[#result.sectors+1] = {id=id, title=name, reason=reason}
    end
    result.passed = #result.passed_ids == #sectors
    return result
end

local minimum_gate = {
    lidar_coverage = true,
    lidar_density_points_per_m2 = true,
    pavement_coverage = true,
}

local function takes_priority(name, next, incumbent)
    if next.passed ~= incumbent.passed then return not next.passed end
    if next.value == nil then return incumbent.value ~= nil end
    if incumbent.value == nil or next.value == incumbent.value then return false end
    if minimum_gate[name] then return next.value < incumbent.value end
    return next.value > incumbent.value
end

-- Presentation summary for the separately evaluated Office sectors. Keep
-- status precedence and stable ties without altering acceptance or reward.
function F.summarize(quality, upload_failure, format_failure)
    local by_id, order, selected, seen = {}, {}, {}, {}
    local result = {metrics={}, reasons={}, areas={}}
    for _, report in ipairs(quality) do by_id[report.id] = report end

    local function remember_reason(reason)
        if reason ~= nil and not seen[reason] then
            seen[reason] = true
            result.reasons[#result.reasons+1] = reason
        end
    end

    local function admit_metrics(group, sector_id)
        for _, row in ipairs(group) do
            local name = row.name
            local item = {name=name, sector_id=sector_id, status=row.status,
                passed=row.status == 'passed', value=row.value}
            if not selected[name] then
                order[#order+1] = name
                selected[name] = item
            elseif takes_priority(name, item, selected[name]) then
                selected[name] = item
            end
        end
    end

    for _, sector in ipairs(sectors) do
        local sector_id = sector[1]
        local report = by_id[sector_id]
        if report then
            admit_metrics(report.cloud_metrics, sector_id)
            admit_metrics(report.pavement_metrics, sector_id)
            for _, reason in ipairs(report.reasons) do remember_reason(reason) end
            for _, area in ipairs(report.areas) do result.areas[#result.areas+1] = area end
        end
    end
    remember_reason(upload_failure)
    remember_reason(format_failure)
    for i, name in ipairs(order) do result.metrics[i] = selected[name] end
    return result
end
