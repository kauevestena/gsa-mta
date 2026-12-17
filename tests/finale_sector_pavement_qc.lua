local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/finale_sector_pavement_qc.lua')
local J, F = GSA.codec, GSA.finale_sector_pavement_qc

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local function station_key(i)
    return type(i) == 'number' and string.format('s%03d',i) or i
end

local function measurements(relative, base)
    return {relative[1]+base[1],relative[2]+base[2],relative[3]+base[3],relative[4]+base[4]}
end

local source, target = read(inputs), read(expected)
assert(source.suite == 'hist-11-sector-pavement-qc/0.1.0' and source.suite == target.suite)
assert(source.section_count == 64 and #source.cases == 9 and #source.cases == #target.results)
local before = J.encode(source)
-- Measurement units are kept distinct. Offsetting truth ensures the core
-- subtracts the reference from measurements rather than treating input as errors.
local zero = {12,-.02,0,1.2}
local reference, id_to_index = {}, {}
for n=0,source.section_count-1 do
    local id = station_key(n)
    reference[#reference+1] = {section_id=id,values=zero}
    id_to_index[id] = n
end
local before_truth = J.encode(reference)
for i, case in ipairs(source.cases) do
    local want = target.results[i]
    assert(want.id == case.id)
    local skipped, updated, submitted = {}, {}, {}
    for _, n in ipairs(case.omit) do skipped[n] = true end
    for _, row in ipairs(case.overrides) do updated[row.section] = row end
    for n=0,source.section_count-1 do
        if not skipped[n] then
            local row = updated[n]
            submitted[#submitted+1] = {section_id=station_key(n),
                point_count=row and row.points or source.default_points,
                values=measurements(row and row.errors or case.default_errors,zero)}
        end
    end
    for _, row in ipairs(case.append) do
        submitted[#submitted+1] = {section_id=station_key(row.section),
            point_count=row.points, values=measurements(row.errors,zero)}
    end
    local held = J.encode(submitted)
    local actual = F.review(reference,submitted)
    assert(J.encode(submitted) == held and J.encode(reference) == before_truth, case.id..' changed inputs')
    assert(actual.passes == want.passes and actual.covered == want.covered
        and math.abs(actual.coverage-want.coverage) < 1e-12, case.id)
    if want.rmse[1] == J.null then
        assert(actual.rmse == nil, case.id..' missing RMSE was fabricated')
    else
        for k=1,4 do
            assert(actual.rmse and math.abs(actual.rmse[k]-want.rmse[k]) < 5e-10, case.id)
        end
    end
    local indices = {}
    for _, id in ipairs(actual.recollect_sections) do indices[#indices+1] = assert(id_to_index[id]) end
    assert(J.encode(indices) == J.encode(want.recollect_sections), case.id..' recollection')
    assert(J.encode(actual.failure_keys) == J.encode(want.failure_keys), case.id..' failure keys')
end
assert(J.encode(source) == before)
print('GSA_MTA_FINALE_PAVEMENT_QC_PASS nine sector reports')
