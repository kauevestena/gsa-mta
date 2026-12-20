local root, path = assert(arg[1]), assert(arg[2])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/park_sprint.lua')
local file = assert(io.open(path, 'rb'))
local fixture = assert(GSA.codec.decode(file:read('*a')))
file:close()
assert(fixture.suite == 'park-sprint-replay/0.1.0')
assert(fixture.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local Park = GSA.park_sprint
local function expect(receipt, expected, label)
    for key, value in pairs(expected) do
        assert(receipt[key] == value, ('%s: %s expected %s, got %s'):format(label, key, tostring(value), tostring(receipt[key])))
    end
end
local function start(mode)
    local r = Park.new()
    assert(r.step(2, {fixture.grid_east_m, 0}, fixture.gates[1], mode, 0, 0, false))
    expect(r.summary(), {state='riding', gate=1, seconds=0, samples=0}, 'untimed approach')
    return r
end
local trace = fixture.crossing_trace
local run = Park.new()
for i, s in ipairs(trace.steps) do
    assert(run.step(s[1], s[2], s[3], trace.mode, 0, 0, false))
    if i == 1 then expect(run.summary(), trace.expected_after_first, 'westbound ignored') end
end
expect(run.summary(), trace.expected, 'swept crossing')
assert(run.step(10, {203, -1.4}, {210, -1.4}, 'bicycle', 20, 0, false))
local detached = run.summary()
detached.medal = 'gold'
expect(run.summary(), trace.expected, 'frozen result')
for _, case in ipairs(fixture.uniform_runs) do
    run = start(case.mode)
    local from = fixture.gates[1]
    local count = 0
    for leg = 1, #fixture.gates - 1 do
        local old, next_gate = fixture.gates[leg], fixture.gates[leg + 1]
        for tick = 1, case.steps_per_leg do
            local u = tick / case.steps_per_leg
            local at = tick == case.steps_per_leg and next_gate or
                {old[1] + (next_gate[1] - old[1]) * u, old[2] + (next_gate[2] - old[2]) * u}
            count = count + 1
            assert(run.step(case.step_s, from, at, case.mode, count <= case.unstable_steps and 5.0001 or 5, -5, false))
            from = at
        end
    end
    expect(run.summary(), {state=case.state, medal=case.medal, seconds=case.seconds,
        samples=count, stable=case.stable}, case.id)
end
for _, case in ipairs(fixture.after_start) do
    run = start('bicycle')
    assert(run.step(0.1, fixture.gates[1], case.to, case.mode, 0, 0, case.fled))
    expect(run.summary(), {state=case.state, seconds=0, samples=0, stable=0, gate=1, medal='none'}, case.id)
end
run = Park.new()
local good, reason = run.step(-1, {-1, 0}, {1, 0}, 'bicycle', 0, 0, false)
assert(not good and reason == 'invalid_step' and run.summary().state == 'ready')
assert(run.step(1, {-1, 0}, {1, 0}, 'car', 0, 0, false) and run.summary().state == 'ready')
local bicycle_gold, bicycle_silver = Park.medal_limits('bicycle')
local cart_gold, cart_silver = Park.medal_limits('handcart')
assert(bicycle_gold == 20 and bicycle_silver == 24 and cart_gold == 59 and cart_silver == 70)
print(('GSA_MTA_PARK_SPRINT_REPLAY_PASS %d'):format(1 + #fixture.uniform_runs + #fixture.after_start))
