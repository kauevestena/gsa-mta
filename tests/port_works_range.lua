local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/tunnel_pose.lua')
dofile(resource .. '/core/port_works_geometry.lua')
dofile(resource .. '/core/port_works_range.lua')
local J, R, T = GSA.codec, GSA.port_works_range, GSA.tunnel_pose

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end

local suite, truth = read(inputs), read(expected)
assert(suite.suite == 'hist-10-works-range/0.1.0' and truth.suite == suite.suite)
local n = 0
for _, case in ipairs(suite.cases) do
    local oracle = assert(truth.cases[case.id])
    local source = oracle.observation
    local estimated = assert(R.observe(case.pose_enu_m, case.heading_rad, case.tick))
    assert(estimated.station == source.station and estimated.corridor == source.corridor)
    assert(estimated.zupt_portal == nil and estimated.position_enu_m == nil and estimated.heading_rad == nil)
    for _, antenna in ipairs({'front','rear'}) do
        for _, field in ipairs({'origin','east','north','up'}) do
            assert(math.abs(estimated[antenna][field]-source[antenna][field]) < 1e-9)
        end
    end
    -- The independently prepared raw record is the only input to the solve.
    local before = J.encode(source)
    local ok, result = pcall(R.solve, source, case.time_s)
    assert(J.encode(source) == before)
    if oracle.solve == J.null then
        assert(not ok and string.find(result, 'outside worksite lane', 1, true))
    else
        assert(ok and result.time_s == oracle.solve.time_s)
        assert(math.abs(result.heading_rad-oracle.solve.heading_rad) < 1e-8)
        for axis = 1, 3 do
            assert(math.abs(result.position_enu_m[axis]-oracle.solve.position_enu_m[axis]) < 1e-7)
        end
    end
    n = n + 1
end
assert(n == 6)
local raw = truth.cases['south-eastbound'].observation
for _, mutate in ipairs({
    function(o) o.corridor = nil end,
    function(o) o.corridor = 'port_tunnel' end,
    function(o) o.zupt_portal = 0 end,
    function(o) o.station = 40 end,
    function(o) o.rear.up = 25 end,
    function(o) o.front.origin = 0 end,
    function(o) o.rear = o.front end,
}) do
    local sample = J.decode(J.encode(raw))
    mutate(sample)
    assert(not pcall(R.solve, sample, 1))
end
assert(not pcall(T.solve, raw, 1), 'Ghost ranges cannot become a tunnel stop or pose')
print('GSA_MTA_PORT_WORKS_RANGE_PASS original range measurements and range-only poses')
