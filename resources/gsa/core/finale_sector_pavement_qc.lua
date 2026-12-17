-- Original HIST-11 Office pavement verdict for prepared observations only.
-- Does not choose cloud quality, verify uploads, settle, or write a save.
GSA = GSA or {}
local F = {}
GSA.finale_sector_pavement_qc = F
local prefix = 'cq.failure.pavement_'
local names = {'elevation_rmse','cross_slope','rut_depth','iri_roughness'}
local limits = {.020,.005,3.0,.50}
local slack = 1e-12

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

function F.review(reference, observations)
    assert(#reference > 0, 'expected at least one reference section')
    local selected = {}
    for _, record in ipairs(observations) do
        if type(record) == 'table' and type(record.section_id) == 'string'
                and record.section_id:find('%S') then
            assert(finite(record.point_count) and record.point_count == math.floor(record.point_count),
                'invalid prepared point count')
            local old = selected[record.section_id]
            if not old or record.point_count > old.point_count then
                selected[record.section_id] = record
            end
        end
    end
    local sums, recollect, failures = {0,0,0,0}, {}, {}
    local covered = 0
    for _, truth in ipairs(reference) do
        local obs = selected[truth.section_id]
        if not obs or obs.point_count < 15 then
            recollect[#recollect+1] = truth.section_id
        else
            covered = covered+1
            for k=1,4 do
                local value, target = obs.values[k], truth.values[k]
                assert(finite(value) and finite(target), 'invalid prepared pavement measurement')
                local err = value-target
                sums[k] = sums[k]+err*err
                assert(finite(sums[k]), 'pavement squared error overflow')
            end
        end
    end
    local coverage = covered/#reference
    local passes = covered > 0 and coverage+slack >= .95
    if not passes then failures[#failures+1] = prefix..'coverage' end
    local rmse = covered > 0 and {} or nil
    for k=1,4 do
        if rmse then rmse[k] = math.sqrt(sums[k]/covered) end
        if not rmse or rmse[k] > limits[k]+slack then
            passes = false
            failures[#failures+1] = prefix..names[k]
        end
    end
    if #recollect > 0 then failures[#failures+1] = prefix..'section_sparse_or_missing' end
    table.sort(failures)
    return {
        passes=passes, covered=covered, coverage=coverage, rmse=rmse,
        failure_keys=failures, recollect_sections=recollect,
    }
end
