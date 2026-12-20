local root, path = assert(arg[1]), assert(arg[2])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/park_sprint.lua')
local f = assert(io.open(path, 'rb'))
local fixture = assert(GSA.codec.decode(f:read('*a')))
f:close()
assert(fixture.suite == 'gimbalina-head-attitude/0.1.0')
assert(fixture.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.angles == 'radians')
local Park = GSA.park_sprint
local function near(actual, expected, id)
    assert(math.abs(actual - expected) < 1e-10, id .. ': ' .. actual .. ' vs ' .. expected)
end
for _, c in ipairs(fixture.attitude) do
    local pitch, roll, phase = Park.head_attitude(c.stress, c.phase, c.dt_s, c.body[1], c.body[2])
    near(pitch, c.residual[1], c.id .. ' pitch')
    near(roll, c.residual[2], c.id .. ' roll')
    near(phase, (c.phase + 2 * math.pi * 4.5 * c.dt_s) % (2 * math.pi), c.id .. ' phase')
    local run = Park.new()
    assert(run.step(1, {-1, 0}, {0, 0}, 'bicycle', 0, 0, false))
    assert(run.step(c.dt_s, {0, 0}, {1, 0}, 'bicycle', math.deg(pitch), math.deg(roll), false))
    local result = run.summary()
    assert(result.samples == 1 and result.stable == (c.steady and 1 or 0), c.id)
end
for _, c in ipairs(fixture.bank) do
    near(Park.body_roll(c.mode, c.riding, c.old_heading, c.heading, c.dt_s, c.speed, c.steer, c.old_bank),
        c.expected_roll, c.id)
end
print(('GSA_MTA_PARK_SPRINT_HEAD_PASS %d'):format(#fixture.attitude + #fixture.bank))
