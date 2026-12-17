local root, inputs, expected, geometry = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
for _, name in ipairs({'codec','finale_sector_geometry','finale_sector_cloud_planes'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J, G, F = GSA.codec, GSA.finale_sector_geometry, GSA.finale_sector_cloud_planes

local function read(path)
    local f = assert(io.open(path,'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end
local function close(value,want,context)
    assert(math.abs(value-want) < 5e-10,context)
end

local source, target, authored = read(inputs), read(expected), read(geometry)
assert(source.suite == 'hist-11-sector-cloud-planes/0.1.0' and source.suite == target.suite)
assert(#source.cases == 4 and #source.cases == #target.results)
local reference_by_chainage = {}
for _, id in ipairs(G.sector_ids()) do
    local references = G.cloud_check_patches(id)
    assert(#references == 2 and #target.checkpoint_ids[id] == 2)
    local fixed = authored.sectors[id]
    local anchor = G.anchors(id)
    local by_chainage = {}
    reference_by_chainage[id] = by_chainage
    for n, ref in ipairs(references) do
        local chainage = ({16,48})[n]
        assert(ref.id == target.checkpoint_ids[id][n] and ref.chainage_m == chainage)
        close(ref.center_enu_m[1],anchor.start[1]+chainage,id)
        close(ref.center_enu_m[2],anchor.start[2],id)
        close(ref.center_enu_m[3],fixed.check_up_m[n],id)
        assert(ref.half_width_m == 1.25)
        by_chainage[chainage] = ref
    end
end
for i, case in ipairs(source.cases) do
    local want = target.results[i]
    assert(want.id == case.id)
    local refs, points = reference_by_chainage[case.sector], {}
    for _, row in ipairs(case.points) do
        local center = refs[row[1]].center_enu_m
        points[#points+1] = {center[1]+row[2],center[2]+row[3],center[3]+row[4]}
    end
    local held = J.encode(points)
    local actual = F.review(case.sector,points)
    assert(J.encode(points) == held,'modified protected measurements')
    assert(actual.passes == want.passes and #actual.patches == 2,case.id)
    assert(J.encode(actual.recollect) == J.encode(want.recollect),case.id..' recollection')
    for n, patch in ipairs(actual.patches) do
        assert(patch.id == target.checkpoint_ids[case.sector][n] and patch.sample_count == want.samples[n]
            and patch.allowed_rmse_m == .050 and patch.passed == (want.recollect[patch.id] == nil),case.id)
        if want.rmse_m[n] == J.null then
            assert(patch.rmse_m == nil,'fabricated empty patch RMSE')
        else
            close(patch.rmse_m,want.rmse_m[n],case.id..' RMSE')
        end
        close(patch.max_abs_m,want.max_abs_m[n],case.id..' peak')
    end
end
print('GSA_MTA_FINALE_CLOUD_PLANES_PASS four independent check replays')
