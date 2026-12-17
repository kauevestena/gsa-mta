local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/finale_sector_geometry.lua')
local J, F = GSA.codec, GSA.finale_sector_geometry

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local function close(actual, expected)
    assert(math.abs(actual-expected) <= 1e-9, tostring(actual) .. ' != ' .. tostring(expected))
end

local input, truth = read(inputs), read(expected)
assert(input.suite == 'hist-11-sector-geometry/0.1.0' and truth.suite == input.suite)
local ids = F.sector_ids()
assert(#ids == 4 and #input.sectors == #ids and #input.probes == 12)
for i, row in ipairs(input.sectors) do
    local id = ids[i]
    assert(row.id == id)
    local s, target = assert(F.anchors(id)), assert(truth.sectors[id])
    assert(s.start[1] == row.start_east_m and s.start[2] == row.north_m)
    assert(s.finish[1] == target.end_east_m and s.upload[1] == target.upload_east_m)
    assert(s.finish[2] == s.start[2] and s.upload[2] == s.start[2])
    assert(s.view_half_width_m == input.north_edge_offset_m)
    for j, point in ipairs({s.start, s.finish, s.upload}) do
        close(point[3], target.drive_up_m[j])
    end
    assert(#s.check_chainages_m == 2 and #input.chainages_m == 2)
    for j, chainage in ipairs(s.check_chainages_m) do
        assert(chainage == input.chainages_m[j])
        local east, north = s.start[1]+chainage, s.start[2]
        close(F.surface_up(id,east,north), target.check_up_m[j])
        close(F.surface_up(id,east,north+s.view_half_width_m), target.north_edge_up_m[j])
    end
    for j, probe in ipairs(input.probes) do
        local anchor = assert(probe.relative_to == 'end' and s.finish or s[probe.relative_to])
        local offset = probe.offset_enu_m
        local e, n = anchor[1]+offset[1], anchor[2]+offset[2]
        assert(probe.kind == 'lane' or probe.kind == 'upload')
        local up = probe.kind == 'lane' and F.drive_up(id,e) or anchor[3]
        local point = {e, n, up+offset[3]}
        local actual = (probe.kind == 'lane' and F.lane_at or F.upload_at)(point)
        assert(actual == (truth.probe_matches_each_sector[j] and id or nil), id .. ': probe ' .. j)
    end
end
local serra = F.anchors('final_sector_serra')
close(serra.finish[3]-serra.start[3], 1.792)
assert(F.lane_at(serra.finish) == 'final_sector_serra')
assert(not F.lane_at({serra.finish[1],serra.finish[2],serra.start[3]}))
assert(not F.lane_at({serra.finish[1],serra.finish[2],serra.finish[3]+1.025}))
assert(F.lane_at({serra.finish[1],serra.finish[2],serra.finish[3]+1.025}, .05) == 'final_sector_serra')
serra.start[1], serra.check_chainages_m[1] = 0, 0
assert(F.anchors('final_sector_serra').start[1] == 501520)
assert(F.anchors('final_sector_serra').check_chainages_m[1] == 16)
assert(not F.lane_at({0/0,7401608,133}) and not F.upload_at({math.huge,7401608,133}))
assert(not F.anchors('missing') and not F.surface_up('missing',0,0))
print('GSA_MTA_FINALE_SECTOR_GEOMETRY_PASS four original strips and 48 probes')
