local root, input, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root .. '/core/codec.lua')
dofile(root .. '/core/finale_sector_strip_support.lua')
local J, F = GSA.codec, GSA.finale_sector_strip_support

local function read(path)
    local f = assert(io.open(path, 'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local source, target = read(input), read(expected)
-- The fixture encodes absent values as JSON null; the Lua core leaves them absent.
assert(source.suite == 'hist-11-sector-strip-support/0.1.0' and source.suite == target.suite)
assert(#source.cases == 9 and #source.cases == #target.results)
local before, gaps = J.encode(source), 0
for k, case in ipairs(source.cases) do
    local actual = F.support(case, source.station_index)
    if actual.gap_reason then
        assert(actual.rut_mm == nil, case.id)
        gaps = gaps+1
    else
        assert(type(actual.rut_mm) == 'number', case.id)
    end
    actual.rut_mm = actual.rut_mm or J.null
    actual.gap_reason = actual.gap_reason or J.null
    assert(J.encode(actual) == J.encode(target.results[k]), case.id)
end
assert(gaps == 6 and J.encode(source) == before)
print('GSA_MTA_FINALE_SECTOR_STRIP_SUPPORT_PASS nine stations')
