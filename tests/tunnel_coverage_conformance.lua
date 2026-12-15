-- Replay shared HIST-06 coverage inputs through the resource's Lua evaluator.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/tunnel_coverage.lua')
local C, J = GSA.tunnel_coverage, GSA.codec

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-06-coverage-qc/0.1.0' and suite.mission == 'HIST-06'
    and suite.surface_id == 'tunnel_road')

local clipped = {}
for index, cell in ipairs(suite.full_cells) do clipped[index] = cell end
clipped[#clipped] = suite.clipped_last_cell
local supports = {full = suite.full_cells, ['east-clipped'] = clipped}
local probes = {}
for _, case in ipairs(suite.cases) do
    assert(probes[case.id] == nil, 'duplicate case: ' .. case.id)
    local cells = assert(supports[case.support], 'unknown cell support: ' .. case.support)
    local result = C.evaluate(suite.surface_id, cells, case.distinct_valid_counts)
    if next(result.recollection_areas) == nil then result.recollection_areas = J.empty_object end
    probes[case.id] = result
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision,
    runtime = 'headless ' .. _VERSION, input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
