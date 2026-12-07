-- Replay the shared scene through the resource's facade services.
local resource, input_path, evaluation_path = arg[1], arg[2], arg[3]
local output_path, revision, digest = arg[4], arg[5], arg[6]
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'facades', 'quality'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end

local F, Q, J = GSA.facades, GSA.quality, GSA.codec
local function read_json(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end

local function custody_outcome(session, record)
    local accepted, reason = F.acquire(session, record)
    if reason then return reason end
    assert(accepted, 'Missing custody outcome')
    return 'accepted'
end

local function capture(session, scene, step, index)
    local pose = {origin = step.origin_m, heading = 0}
    local outcomes, records = {}, {}
    for _, id in ipairs(F.ids) do
        local image, rejection = Q.capture(F.intrinsics, pose, scene[id], step.velocity_mps)
        if image then
            local record = {
                id = index .. '-' .. id, feature_id = id, origin = pose.origin, heading = pose.heading,
                pixel = image.pixel, tick = index * 60, qualified = true,
                cells = image.cells, blur_px = image.blur_px
            }
            local outcome = custody_outcome(session, record)
            if outcome == 'accepted' then records[#records + 1] = record end
            outcomes[#outcomes + 1] = outcome
        else
            outcomes[#outcomes + 1] = assert(rejection)
        end
    end
    return outcomes, records
end

local suite, references = read_json(input_path), read_json(evaluation_path)
local session, probes = F.new(true), {}
local last_records
for index, step in ipairs(suite.steps) do
    local outcomes = {}
    if step.op == 'capture' then
        outcomes, last_records = capture(session, suite.scene, step, index)
    elseif step.op == 'repeat_last_capture' then
        for _, record in ipairs(assert(last_records, 'No capture to repeat')) do
            outcomes[#outcomes + 1] = custody_outcome(session, record)
        end
    elseif step.op == 'deliver' then
        local settlement = F.deliver(session, references)
        outcomes[1] = settlement.reason or settlement.status
    elseif step.op == 'reload' then
        session = F.restore(J.encode(session))
        outcomes[1] = 'restored'
    else
        error('Unknown facade operation: ' .. tostring(step.op))
    end
    if step.probe then
        local product = F.process(session)
        local qc = F.evaluate(product, references)
        probes[step.probe] = {
            outcomes = outcomes, observations = #session.observations, features = #product.points,
            area_m2 = product.covered_area_m2, qc = qc.reason or qc.status, rmse_m = qc.rmse_m or J.null,
            settled = session.settled, ledger = session.payment
        }
    end
end

local output = assert(io.open(output_path, 'wb'))
assert(output:write(J.encode({
    implementation = 'gsa-mta', revision = revision, runtime = 'headless ' .. _VERSION,
    suite = suite.suite, input_sha256 = digest, probes = probes
}), '\n'))
assert(output:close())
