-- Replay shared HIST-01 inputs through the resource's story state.
local resource, input_path, output_path, revision, digest = arg[1], arg[2], arg[3], arg[4], arg[5]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/progression.lua')

local P, J = GSA.progression, GSA.codec
local input = assert(io.open(input_path, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())

local probes = {}
for _, variant in ipairs(suite.variants) do
    local campaign = P.new(variant)
    assert(campaign.mission_id == suite.mission)
    probes[variant] = {}
    for _, step in ipairs(suite.steps) do
        local outcome
        if step.op == 'inspect' then
            outcome = campaign.state
        elseif step.op == 'reload' then
            campaign = P.restore(J.encode(campaign))
            assert(campaign.variant == variant)
            outcome = 'restored'
        elseif step.op == 'deliver' then
            outcome = P.deliver(campaign, step.contract, step.qc_pass)
        else
            local action = assert(P[step.op], 'Unknown progression operation: ' .. step.op)
            outcome = action(campaign)
        end
        local view = P.view(campaign)
        view.outcome = outcome
        probes[variant][step.probe] = view
    end
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    suite = suite.suite, input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
