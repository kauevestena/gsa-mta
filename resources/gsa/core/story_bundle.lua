-- Internal HIST-01 image submission. Thumbnails contain only synthetic facade
-- geometry and a fictional sensitive patch, never GTA screen or player data.
local A = GSA.story_survey
local B = {contract_id = 'contract_hist_01'}
GSA.story_bundle = B

local format = 'gsa_bundle_v1'
local width, height, stride = 16, 12, 20
local mask, sensitive, facade, background = '20', 'e0', 'a0', '10'

local function cell(pixel)
    return math.floor(pixel[1] / stride) + 1, math.floor(pixel[2] / stride) + 1
end

local function thumbnails(result)
    local cx, cy = cell(result.pixel)
    local min_x, max_x, min_y, max_y = cx, cx, cy, cy
    for _, pixel in ipairs(result.cell_pixels or {}) do
        local x, y = cell(pixel)
        min_x, max_x = math.min(x, min_x), math.max(x, max_x)
        min_y, max_y = math.min(y, min_y), math.max(y, max_y)
    end
    local pixels = {}
    for y = 1, height do
        for x = 1, width do
            local inside = x >= min_x and x <= max_x and y >= min_y and y <= max_y
            pixels[#pixels + 1] = inside and facade or background
        end
    end
    local sensitive_index = (cy - 1) * width + cx
    pixels[sensitive_index] = sensitive
    local clear = table.concat(pixels)
    pixels[sensitive_index] = mask
    return clear, table.concat(pixels)
end

function B.build(survey)
    local images = {}
    for index, exposure in ipairs(survey.exposures) do
        local result = A.evaluate(exposure)
        if result.pixel then
            local clear, redacted = thumbnails(result)
            images[#images + 1] = {
                exposure_index = index, feature_id = result.feature_id, width = width, height = height,
                gray8_hex = index <= (survey.redacted_through or 0) and redacted or clear
            }
        end
    end
    return {
        schema_version = 1, delivery_format = format, contract_id = B.contract_id,
        product = 'images', source = 'synthetic_facades', full_texture_persisted = false, images = images
    }
end

function B.report(survey, bundle)
    local report = A.inspect(survey)
    report.format_valid, report.privacy_redacted = false, false
    if type(bundle) ~= 'table' or bundle.schema_version ~= 1 or bundle.delivery_format ~= format
        or bundle.contract_id ~= B.contract_id or bundle.product ~= 'images'
        or bundle.source ~= 'synthetic_facades' or bundle.full_texture_persisted ~= false
        or type(bundle.images) ~= 'table' or #bundle.images ~= report.valid_images or #bundle.images == 0 then
        return report
    end
    report.delivery_format = bundle.delivery_format
    local ordinal, all_redacted = 0, true
    for index, exposure in ipairs(survey.exposures) do
        local result = A.evaluate(exposure)
        if result.pixel then
            ordinal = ordinal + 1
            local image = bundle.images[ordinal]
            if type(image) ~= 'table' or image.exposure_index ~= index or image.feature_id ~= result.feature_id
                or image.width ~= width or image.height ~= height then
                return report
            end
            local clear, redacted = thumbnails(result)
            if image.gray8_hex == clear then
                all_redacted = false
            elseif image.gray8_hex ~= redacted then
                return report
            end
        end
    end
    report.format_valid, report.privacy_redacted = true, all_redacted
    return report
end
