local resource, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/science.lua')
dofile(resource .. '/core/port_works_geometry.lua')
local J, S, W = GSA.codec, GSA.science, GSA.port_works_geometry

local function read(path)
    local file = assert(io.open(path, 'rb'))
    local raw = assert(file:read('*a'))
    assert(file:close())
    return J.decode(raw)
end

local suite, truth = read(inputs), read(expected)
assert(suite.suite == 'hist-10-works-geometry/0.1.0' and truth.suite == suite.suite)
assert(W.station(-1) == nil and W.station(truth.station_count) == nil)
for i = 0, truth.station_count-1 do assert(W.station(i)) end
for index, point in pairs(truth.station_witnesses) do
    local station = assert(W.station(tonumber(index)))
    for component = 1, 3 do assert(math.abs(station[component]-point[component]) < 1e-9) end
    station[1] = -1
    assert(W.station(tonumber(index))[1] == point[1], 'station copy must not change the site')
end
local result = {}
for _, sample in ipairs(suite.cases) do
    local xyz = S.to_engine(sample.point_enu_m)
    local point = S.from_engine(xyz)
    assert(J.encode(point) == J.encode(sample.point_enu_m), 'engine position round-trip changed ENU')
    local nearest = W.nearest_station(point)
    local pad = W.upload_pad_at(point)
    local lane = W.is_survey_lane(point, sample.lane_tolerance_m)
    assert(not result[sample.id])
    result[sample.id] = {nearest, pad == nil and J.null or pad, lane}
end
assert(J.encode(result) == J.encode(truth.geometry), J.encode(result))
assert(W.upload_pad_at({500327,7401360,math.huge}) == nil)
assert(W.nearest_station({500327,0/0,100}) == nil)
assert(not W.is_survey_lane({500220,7401360,100}, -0.1))
print('GSA_MTA_PORT_WORKS_GEOMETRY_PASS original station, pad and lane lookups')
