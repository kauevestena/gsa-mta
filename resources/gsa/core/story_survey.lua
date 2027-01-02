-- Local placement of the legacy east-west facade row for the MTA prototype.
-- One 2 x 2 m synthetic support cell per named facade.
local S, P, Q = GSA.science, GSA.platform, GSA.quality
local ids, cell_size = GSA.story_images.facade_ids, GSA.story_images.cell_size_m
local A = {capture_limit = 100}
GSA.story_survey = A

local lens = GSA.facades.lenses[GSA.facades.standard].intrinsics
local spacing, setback = 10, 12

local function finite(n)
    return type(n) == 'number' and n == n and math.abs(n) < math.huge
end

local function vector(v)
    return type(v) == 'table' and #v == 3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

-- Published camera station centers only. No target/check truth or scene validation.
function A.public_site_span()
    return {count=#ids,east_min=0,east_max=(#ids-1)*spacing,north_min=0,north_max=0}
end

function A.new(anchor, dimension, interior)
    return {schema_version = 1, anchor = anchor, dimension = dimension, interior = interior, exposures = {}}
end

local function station(position)
    local index = math.floor(position[1] / spacing + 0.5) + 1
    if ids[index] and math.abs(position[2]) <= 5 and math.abs(position[3]) <= 3 then
        return index
    end
end

-- Obstruction is a shutter-time physical observation, optional for legacy clear frames.
local function fraction(v) return finite(v) and v>=0 and v<=1 end

function A.capture(survey, xyz, velocity, obstruction)
    if not vector(xyz) or not vector(velocity) or (obstruction~=nil and not fraction(obstruction)) then return nil, 'frame_unavailable' end
    local position = S.sub(xyz, survey.anchor)
    if not station(position) then return nil, 'outside_route' end
    if #survey.exposures >= A.capture_limit then return nil, 'capture_limit' end
    local exposure = {position = position, velocity = velocity}
    if obstruction and obstruction>0 then
        -- Older engines reject schema 2 instead of silently treating a
        -- contaminated exposure as clear during a rollback.
        survey.schema_version=2
        exposure.lens_obstruction=obstruction
    end
    survey.exposures[#survey.exposures + 1] = exposure
    return A.evaluate(exposure, true)
end

function A.evaluate(exposure, include_framing_demo)
    local index = station(exposure.position)
    local target = {(index - 1) * spacing, setback, 1}
    -- Original camera-quality threshold is strictly >20%. Cleaning today
    -- cannot reinterpret or make an earlier contaminated shutter valid.
    if (exposure.lens_obstruction or 0)>.2 then
        return {feature_id=ids[index],reason='lens_obstruction'}
    end
    local pose = P.pose(exposure.position, 0, P.profiles.handheld)
    local pixel, reason, blur = Q.sample(lens, pose, target, exposure.velocity)
    local result = {feature_id = ids[index], pixel = pixel, reason = reason, blur_px = blur}
    if pixel then
        result.cell_pixels = Q.sample_cell(lens, pose, target, cell_size, exposure.velocity)
        if include_framing_demo == true then
            -- 8 x 2 m original face dimensions on the existing virtual target only.
            -- This receipt exists only for a new shutter, not the saved log or replay.
            local projected, cells = 0, {}
            for column = 0, 3 do
                local center = S.add(target, {column * 2 - 3, 0, 0})
                if Q.sample_cell(lens, pose, center, 2, exposure.velocity) then
                    projected = projected + 1
                    cells[#cells+1] = string.format("coverage/%s/%d/0", ids[index], column)
                end
            end
            result.framing_demo_columns = projected
            result.framing_demo_cells = cells
        end
    end
    return result
end


-- Read-only recomputation of distinct virtual 2 m cells from the complete
-- field log. It includes not-yet-protected exposures, is not Office evidence,
-- and does not replace the legacy one-cell-per-facade delivery report.
function A.inspect_framing(survey)
    local seen, count = {}, 0
    for _, exposure in ipairs(survey.exposures) do
        local result = A.evaluate(exposure, true)
        for _, cell in ipairs(result.framing_demo_cells or {}) do
            if not seen[cell] then seen[cell], count = true, count + 1 end
        end
    end
    local first, missing
    for _, facade in ipairs(ids) do
        local columns = {}
        for column=0,3 do
            if not seen[string.format("coverage/%s/%d/0", facade, column)] then
                columns[#columns+1] = tostring(column+1)
            end
        end
        if #columns>0 then first, missing=facade, columns; break end
    end
    return {covered_cells=count, total_cells=#ids*4, covered_area_m2=count*4, total_area_m2=#ids*16,
        first_incomplete=first, missing_columns=missing}
end

function A.inspect(survey)
    local observed, covered = {}, {}
    local valid = 0
    for _, exposure in ipairs(survey.exposures) do
        local result = A.evaluate(exposure)
        if result.pixel then
            valid = valid + 1
            observed[result.feature_id] = true
            if result.cell_pixels then covered[result.feature_id] = true end
        end
    end
    local features, cells, first_missing, first_partial = {}, 0
    for index, id in ipairs(ids) do
        if observed[id] then
            features[#features + 1] = id
            if covered[id] then cells = cells + 1
            elseif not first_partial then first_partial = index end
        elseif not first_missing then
            first_missing = index
        end
    end
    local next_index = first_missing or first_partial
    local count = #survey.exposures
    return {
        feature_ids = features, cell_size_m = cell_size, area_coverage = cells / #ids,
        valid_image_fraction = count > 0 and valid / count or 0,
        images = count, valid_images = valid, covered_cells = cells,
        next_station = next_index and S.add(survey.anchor, {(next_index - 1) * spacing, 0, 0}),
        next_feature_id = next_index and ids[next_index], next_needs_photo = first_missing ~= nil
    }
end

function A.restore(survey)
    assert(type(survey) == 'table' and (survey.schema_version == 1 or survey.schema_version == 2) and vector(survey.anchor)
        and finite(survey.dimension) and finite(survey.interior)
        and type(survey.exposures) == 'table' and #survey.exposures <= A.capture_limit, 'Invalid story survey')
    assert((survey.spotter_challenge==nil and survey.lens_obstruction==nil)
        or (survey.schema_version==2 and survey.spotter_challenge==true and fraction(survey.lens_obstruction)), 'Invalid spotter challenge')
    local redacted = survey.redacted_through or 0
    assert(finite(redacted) and redacted % 1 == 0 and redacted >= 0
        and redacted <= #survey.exposures, 'Invalid redaction revision')
    for index, exposure in pairs(survey.exposures) do
        assert(type(index) == 'number' and index >= 1 and index % 1 == 0 and index <= #survey.exposures
            and type(exposure) == 'table' and vector(exposure.position)
            and vector(exposure.velocity) and station(exposure.position)
            and (exposure.lens_obstruction==nil or (survey.schema_version==2 and fraction(exposure.lens_obstruction))), 'Invalid story exposure')
    end
    for index = 1, #survey.exposures do assert(survey.exposures[index], 'Missing story exposure') end
    return survey
end
