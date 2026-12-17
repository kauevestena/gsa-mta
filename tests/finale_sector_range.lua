local r, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(r .. '/core/codec.lua')
dofile(r .. '/core/tunnel_pose.lua')
dofile(r .. '/core/finale_sector_geometry.lua')
dofile(r .. '/core/finale_sector_range.lua')
local J, G, R = GSA.codec, GSA.finale_sector_geometry, GSA.finale_sector_range

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local function close(a,b,eps)
    assert(math.abs(a-b) <= eps, tostring(a) .. ' != ' .. tostring(b))
end

local input, truth = read(inputs), read(expected)
assert(input.suite == 'hist-11-sector-range/0.1.0' and truth.suite == input.suite)
assert(#input.cases == 9)
local accepted, rejected = 0, 0
for _, c in ipairs(input.cases) do
    local want = truth.cases[c.id]
    local marks, offset = G.anchors(c.sector), c.drive_offset_enu_m
    local e = marks.start[1]+offset[1]
    local p = {e,marks.start[2]+offset[2],G.drive_up(c.sector,e)+offset[3]}
    local observed = assert(R.observe(c.sector,p,c.heading_rad,c.tick))
    assert(observed.station == want.observation.station and observed.corridor == c.sector)
    assert(observed.corridor == want.observation.corridor and observed.zupt_portal == nil)
    for _, side in ipairs({'front','rear'}) do
        for _, range in ipairs({'origin','east','north','up'}) do
            close(observed[side][range], want.observation[side][range], 2e-9)
        end
    end
    local before = J.encode(want.observation)
    local ok, solved = pcall(R.solve,want.observation,c.time_s)
    if want.solve ~= J.null then
        assert(ok,c.id .. ': ' .. tostring(solved))
        accepted = accepted + 1
        for i = 1,3 do close(solved.position_enu_m[i],want.solve.position_enu_m[i],1e-7) end
        close(solved.heading_rad,want.solve.heading_rad,1e-8)
        assert(solved.time_s == want.solve.time_s and solved.zupt_portal == nil)
    else
        rejected = rejected + 1
        assert(not ok and tostring(solved):find('inconsistent finale range geometry',1,true),c.id)
    end
    assert(J.encode(want.observation) == before,'solve mutated recorded data')
end
assert(accepted == 7 and rejected == 2)
local raw = truth.cases['serra-sloped'].observation
for _, change in ipairs({{'station',-1}, {'station',9}, {'station',1.5},
                         {'corridor','missing'}, {'zupt_portal',0}, {'zupt_portal',1},
                         {'rear',raw.front}}) do
    local packet = J.decode(J.encode(raw))
    packet[change[1]] = change[2]
    assert(not pcall(R.solve,packet,0),change[1])
end
assert(not R.observe('missing',{0,0,0},0,1))
assert(not R.observe('final_sector_serra',{0/0,0,0},0,1))
print('GSA_MTA_FINALE_SECTOR_RANGE_PASS nine original range observations')
