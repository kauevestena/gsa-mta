local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
dofile(root..'/core/codec.lua')
dofile(root..'/core/finale_sector_cloud_unique.lua')
local J, F = GSA.codec, GSA.finale_sector_cloud_unique

local function read(path)
    local f = assert(io.open(path,'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local source, target = read(inputs), read(expected)
assert(source.suite == 'hist-11-sector-cloud-unique/0.1.0' and source.suite == target.suite)
assert(#source.cases == 4 and #source.cases == #target.results)
for n, case in ipairs(source.cases) do
    local want = target.results[n]
    assert(want.id == case.id)
    local rows, originals = {}, {}
    for _, row in ipairs(case.observations) do
        if row == J.null then
            rows[#rows+1] = false
        else
            local item = {label=row[1],sample_id=row[2],physical_timestamp_seconds=row[3],
                position_enu_m={row[4],row[5],row[6]},return_number=row[7]}
            rows[#rows+1] = item
            originals[item.label] = item
        end
    end
    local before = J.encode(rows)
    local got = F.select(rows)
    assert(J.encode(rows) == before,case.id..' modified input')
    assert(got.raw_count == want.raw_count and got.unique_count == want.unique_count,case.id)
    assert(#got.kept == #want.retained,case.id)
    for i, label in ipairs(want.retained) do
        assert(got.kept[i] == originals[label],case.id..' replaced or reordered original '..label)
    end
end
-- Two distinct physical times at modern epoch scale must not collapse from
-- Lua's short default numeric format. Exercise the actual signed ID limits.
local negative = {sample_id='-9223372036854775808', physical_timestamp_seconds=1700000000.0,
    position_enu_m={500576,7400596,100.06}, return_number=1}
local positive = {sample_id='9223372036854775807', physical_timestamp_seconds=1700000000.000001,
    position_enu_m=negative.position_enu_m, return_number=1}
local distinct = F.select({negative,positive})
assert(distinct.unique_count == 2 and distinct.kept[1] == negative and distinct.kept[2] == positive,
    'widened timestamp formatting or lost a signed limit ID')
print('GSA_MTA_FINALE_CLOUD_UNIQUE_PASS four ordered sample traces')
