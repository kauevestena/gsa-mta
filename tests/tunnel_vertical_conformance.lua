-- Replay shared HIST-06 vertical inputs through the resource's Lua evaluator.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/tunnel_vertical.lua')
local T, J = GSA.tunnel_vertical, GSA.codec

local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-06-vertical-qc/0.1.0' and suite.mission == 'HIST-06')

local probes = {}
for _, case in ipairs(suite.cases) do
    assert(probes[case.id] == nil, 'duplicate case: ' .. case.id)
    -- The synthetic east offset is within support and is not a vertical residual.
    local result = T.evaluate(case.plate_residuals_m)
    for i = 1, 3 do
        result.plate_rmse_m[i] = result.plate_rmse_m[i] or J.null
    end
    result.relative_rmse_m = result.relative_rmse_m or J.null
    probes[case.id] = result
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    suite = suite.suite, implementation = 'gsa-mta', revision = revision,
    runtime = 'headless ' .. _VERSION, input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
