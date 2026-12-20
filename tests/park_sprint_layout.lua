local root, layout_path, replay_path = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/park_sprint.lua')
local function read(path)
    local f = assert(io.open(path, 'rb'))
    local data = assert(GSA.codec.decode(f:read('*a')))
    f:close()
    return data
end
local fixture, replay = read(layout_path), read(replay_path)
assert(fixture.suite == 'park-sprint-layout/0.1.0')
assert(fixture.source_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(fixture.source_revision == replay.source_revision)
local park = GSA.park_sprint
local function near(x, y)
    assert(math.abs(x-y) < 1e-8, tostring(x)..' != '..tostring(y))
end
local function equal_point(a, b)
    for i = 1, 3 do near(a[i], b[i]) end
end
local layout = park.course_layout()
equal_point(layout.grid, fixture.grid_offset_enu_m)
assert(layout.markings_collide == false and fixture.course_markings_collide == false)
near(layout.corridor_north_limit_m, fixture.corridor_north_limit_m)
near(layout.retreat_east_m, fixture.sprint_retreat_limit_east_m)
near(layout.scored_half_width_m, replay.gate_half_width_m)
near(layout.post_half_span_m, fixture.gate_post_half_span_m)
near(layout.paint_width_m, fixture.course_paint_width_m)
equal_point(layout.stall_dimensions, fixture.south_stall_obstacle_dimensions_enu_m)
assert(#layout.gates == #replay.gates and #layout.stalls == #fixture.south_stalls)

-- Independent quarter turn at nonzero elevation, not shared UTM origin.
local quarter = assert(park.course_frame(100, -20, 3.5, math.pi/2))
equal_point(quarter.to_world(4, 7, 2), {93,-16,5.5})
equal_point(quarter.from_world(93,-16,5.5), {4,7,2})
local frame = assert(park.course_frame(-145.7, 535.2, 18.9, -1.17))
local unpack = table.unpack or unpack
local function round_trip(p)
    equal_point(frame.from_world(unpack(frame.to_world(unpack(p)))), p)
end
-- Lua 5.1 and 5.4 use different unpack locations.
for i, gate in ipairs(layout.gates) do
    local e, n = replay.gates[i][1], replay.gates[i][2]
    local role = i == 1 and 'start' or (i == #replay.gates and 'finish' or 'intermediate')
    equal_point(gate.center, {e,n,0})
    assert(gate.role == role)
    near(gate.height_m, fixture.gate_height_m_by_role[role])
    assert(layout.post_half_span_m > layout.scored_half_width_m)
    for side, post in ipairs(gate.posts) do
        equal_point(post, {e,n+(side==1 and -1 or 1)*layout.post_half_span_m,0})
        round_trip(post)
    end
    round_trip(gate.center)
end
for i, stall in ipairs(layout.stalls) do
    local expected = fixture.south_stalls[i]
    assert(stall.label == expected.label and stall.canopy_rgb == expected.canopy_rgb)
    equal_point(stall.center, expected.offset_enu_m)
    assert(stall.center[2] + layout.stall_dimensions[2]/2 < -layout.corridor_north_limit_m)
    near(stall.center[3] - layout.stall_dimensions[3]/2, 0)
    round_trip(stall.center)
end
round_trip(layout.grid)

-- The route/scorer uses its original unrotated coordinates; callers must
-- invert their world sample, not reinterpret authored E/N as native X/Y.
local scorer = park.new()
local a, b = frame.to_world(-3,0,0), frame.to_world(1,0,0)
assert(scorer.step(2, frame.from_world(unpack(a)), frame.from_world(unpack(b)),
    'bicycle', 0, 0, false))
assert(scorer.summary().gate == 1)
near(scorer.summary().seconds, 0.5)
layout.gates[1].center[1], layout.stalls[1].label = 200, 'changed'
assert(park.course_layout().gates[1].center[1] == 0)
assert(park.course_layout().stalls[1].label == fixture.south_stalls[1].label)
assert(park.course_frame(0, 0, 0, math.huge) == nil)
assert(frame.to_world(nil, 0, 0) == nil)
assert(frame.from_world(0, 0, math.huge) == nil)
print(('GSA_MTA_PARK_SPRINT_LAYOUT_PASS %d'):format(#layout.gates + #layout.stalls))
