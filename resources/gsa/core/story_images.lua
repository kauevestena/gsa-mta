-- Commerce Street story acceptance for a report produced by the server's
-- image evaluation pipeline. The pipeline owns coverage, privacy and format validation.
local Q = {}
GSA.story_images = Q
Q.facade_ids = {}
for index = 1, 20 do Q.facade_ids[index] = string.format('facade_%02d', index) end
Q.cell_size_m = 2

local function meets(value, minimum)
    return type(value) == 'number' and value >= minimum and value <= 1
end

function Q.evaluate(report)
    if type(report) ~= 'table' then return {status = 'invalid', reason = 'missing_report'} end
    if report.delivery_format ~= 'gsa_bundle_v1' or report.format_valid ~= true then
        return {status = 'rejected', reason = 'format_invalid'}
    end
    if report.privacy_redacted ~= true then
        return {status = 'rejected', reason = 'privacy_not_redacted'}
    end
    if type(report.feature_ids) ~= 'table' then
        return {status = 'invalid', reason = 'missing_feature_report'}
    end
    local observed, missing = {}, {}
    for _, id in ipairs(report.feature_ids) do
        if type(id) == 'string' then observed[id] = true end
    end
    for _, id in ipairs(Q.facade_ids) do
        if not observed[id] then missing[#missing + 1] = id end
    end
    if #missing > 0 then return {status = 'insufficient', reason = 'missing_features', missing = missing} end
    if report.cell_size_m ~= Q.cell_size_m or not meets(report.area_coverage, 0.90) then
        return {status = 'rejected', reason = 'coverage_limit'}
    end
    if not meets(report.valid_image_fraction, 0.80) then
        return {status = 'rejected', reason = 'image_quality'}
    end
    return {status = 'approved'}
end
