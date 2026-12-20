local root, path = assert(arg[1]), assert(arg[2])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/park_sprint.lua')
local f = assert(io.open(path, 'rb'))
local fixture = assert(GSA.codec.decode(f:read('*a')))
f:close()
assert(fixture.suite == 'park-sprint-controls/0.1.0')
assert(fixture.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
local Park = GSA.park_sprint

local function near(actual, expected, id)
    assert(math.abs(actual - expected) < 1e-9, id .. ': ' .. tostring(actual) .. ' vs ' .. tostring(expected))
end

for _, c in ipairs(fixture.ticks) do
    local actual = Park.advance_bicycle(c.initial, c.controls, c.dt_s, c.grip)
    for i, v in ipairs(c.expected) do near(actual[i], v, c.id .. ' pose ' .. i) end
end
for _, c in ipairs(fixture.traces) do
    local rider = Park.new_bicycle_preview()
    local tick, gate, crossing = 0, 0, 0
    for _, command in ipairs(c.inputs) do
        for _ = 1, command[1] do
            local state = rider.score().state
            assert(state == 'ready' or state == 'riding', c.id .. ': trace continued past terminal state')
            rider.tick(1 / 60, command[2], command[3], command[4])
            tick = tick + 1
            if rider.score().gate ~= gate then
                gate, crossing = rider.score().gate, crossing + 1
                assert(tick == c.crossing_ticks[crossing], c.id .. ': gate crossed on another tick')
            end
        end
    end
    assert(crossing == #c.crossing_ticks, c.id .. ': crossing count')
    local pose, result = rider.pose(), rider.score()
    for i, v in ipairs(c.end_pose) do near(pose[i], v, c.id .. ' final pose ' .. i) end
    for key, expected in pairs(c.outcome) do
        if key == 'seconds' then near(result[key], expected, c.id)
        else assert(result[key] == expected, c.id .. ': result ' .. key) end
    end
end
print(('GSA_MTA_PARK_SPRINT_CONTROLS_PASS %d'):format(#fixture.ticks + #fixture.traces))
