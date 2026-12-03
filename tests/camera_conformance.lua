-- Replay only shared inputs through the production camera kernel.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/science.lua')
dofile(resource .. '/core/camera.lua')

local function evaluate(case, cameras)
    local camera = GSA.camera
    local value, reason
    if case.op == 'project' then
        value, reason = camera.project(cameras[case.camera], case.point_m)
        if value then return {pixel = value} end
    elseif case.op == 'ray' then
        value, reason = camera.ray(cameras[case.camera], case.pixel)
        if value then return {direction = value} end
    elseif case.op == 'triangulate' then
        value, reason = camera.triangulate(case.a, case.b)
        if value then
            return {enu_m = value.enu_m, ray_separation_m = value.ray_separation_m}
        end
    else
        error('Unknown camera operation: ' .. tostring(case.op))
    end
    return {reason = assert(reason)}
end

local input = assert(io.open(input_path, 'rb'))
local suite = GSA.codec.decode(assert(input:read('*a')))
assert(input:close())
local cases = {}
for id, case in pairs(suite.cases) do
    cases[id] = evaluate(case, suite.cameras)
end
local output = assert(io.open(output_path, 'wb'))
assert(output:write(GSA.codec.encode({
    implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    suite = suite.suite, input_sha256 = digest, cases = cases
}), '\n'))
assert(output:close())
