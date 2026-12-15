-- Replay shared HIST-06 custody snapshots through the resource's office predicates.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/tunnel_custody.lua')
local C, J = GSA.tunnel_custody, GSA.codec

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-06-custody/0.1.0' and suite.mission == 'HIST-06')

local probes = {}
for _, case in ipairs(suite.cases) do
    assert(probes[case.id] == nil, 'duplicate case: ' .. case.id)
    local result = C.evaluate(case)
    -- False means reviewed and failed. Nil means no qualifying batch, so no review ran.
    if result.format_valid == nil then result.format_valid = J.null end
    if result.portal_stops_passed == nil then result.portal_stops_passed = J.null end
    probes[case.id] = result
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision,
    runtime = 'headless ' .. _VERSION, input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
