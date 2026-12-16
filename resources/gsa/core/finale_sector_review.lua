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
