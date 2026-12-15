-- Replay shared HIST-07 form-only inputs through the resource validator.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/viaduct_height_form.lua')
local F, J = GSA.viaduct_height_form, GSA.codec

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-07-height-form/0.1.0' and suite.mission == 'HIST-07')

local probes = {}
for _, case in ipairs(suite.cases) do
    assert(probes[case.id] == nil, 'duplicate case: ' .. case.id)
    local result = F.evaluate(suite.published_controls, case.submissions)
    if result.max_field_error_m == nil then result.max_field_error_m = J.null end
    probes[case.id] = result
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision,
    runtime = 'headless ' .. _VERSION, input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
