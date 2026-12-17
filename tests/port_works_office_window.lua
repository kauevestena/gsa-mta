local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/port_works_review.lua')
local J, W = GSA.codec, GSA.port_works_review

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end

local cases = read(inputs)
assert(cases.suite == 'hist-10-works-office-window/0.1.0' and #cases.samples == 19)
local samples = {}
for i, p in ipairs(cases.samples) do
    samples[i] = {id=p.id, east=p.enu_m[1], north=p.enu_m[2], up=p.enu_m[3],
        intensity=p.intensity, rain=p.spurious_rain}
end
local saved = J.encode(samples)
local selected = assert(W.office_samples(samples))
local ids = {}
for i, point in ipairs(selected) do ids[i] = point.id end
table.sort(ids)
local truth = read(expected)
assert(truth.suite == cases.suite and J.encode(ids) == J.encode(truth.included_ids))
assert(saved == J.encode(samples))

local halfway = (0.21999998390674591064453125 + 0.2199999988079071044921875) / 2
local function point(id, intensity)
    return {id=id, east=500270, north=7401410, up=99.575, intensity=intensity}
end
local previous = point('previous-binary64', halfway - 2^-55)
local exact = point('rounds-to-even', halfway)
local above = point('above-midpoint', halfway + 2^-55)
local near = assert(W.office_samples({previous, exact, above}))
assert(#near == 2 and near[1] == exact and near[2] == above)
for _, inputs in ipairs({{exact, point('nan',0/0)}, {exact, point('infinite',math.huge)}, {[1]=exact,[3]=above}}) do
    local bad, reason = W.office_samples(inputs)
    assert(bad == nil and reason == 'invalid_worksite_samples')
end
print('GSA_MTA_PORT_WORKS_OFFICE_WINDOW_PASS 19 shared samples and binary32 rounding boundaries')
