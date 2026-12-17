local root, inputs, expected = assert(arg[1]), assert(arg[2]), assert(arg[3])
for _, name in ipairs({'codec','finale_sector_geometry','finale_sector_strip_support',
        'finale_sector_pavement_fit','finale_sector_pavement_qc','finale_sector_pavement_replay'}) do
    dofile(root..'/core/'..name..'.lua')
end
local J, F = GSA.codec, GSA.finale_sector_pavement_replay

local function read(path)
    local f = assert(io.open(path,'rb'))
    local raw = assert(f:read('*a'))
    assert(f:close())
    return J.decode(raw)
end

local function has(rows,n)
    for _, i in ipairs(rows) do if i == n then return true end end
    return false
end

local function key(s,n)
    return string.format('%s_strip_0_st_%03d',s.id,n)
end

local source, target = read(inputs), read(expected)
assert(source.suite == 'hist-11-sector-pavement-replay/0.1.0' and source.suite == target.suite)
assert(#source.cases == 2 and #source.cases == #target.results)
local s, t, w = source.sector, source.station_template, source.noisy_station
for i, case in ipairs(source.cases) do
    local want = target.results[i]
    assert(want.id == case.id)
    local lidar, camera = {}, {}
    for n=0,s.section_count-1 do
        local north = has(case.wide_only,n) and t.wide_only_north_offsets_m or t.north_offsets_m
        for x, east in ipairs(t.east_offsets_m) do
            for y, offset in ipairs(north) do
                local drift = n == w.index and w.checker_amplitude_m*(-1)^(x+y) or 0
                lidar[#lidar+1] = {position_enu_m={s.start_east_m+n+east,s.north_m+offset,
                    s.base_up_m+s.crossfall*offset+drift},synthetic_rain=false}
            end
        end
        if not has(case.camera_absent,n) then
            camera[#camera+1] = {chainage_m=n+t.camera_offset_m,strip_index=0,
                lens_obstruction=has(case.lens_blocked,n) and .3 or 0,
                occluded=has(case.occluded,n),rut_mm=n == w.index and w.camera_rut_mm or 0}
        end
    end
    local held_lidar, held_camera = J.encode(lidar), J.encode(camera)
    local actual = F.review(s.id,lidar,camera)
    assert(J.encode(lidar) == held_lidar and J.encode(camera) == held_camera, 'modified saved records')
    local verdict = actual.pavement
    assert(verdict.passes == want.passes and verdict.covered == want.covered
        and verdict.coverage == want.coverage and J.encode(verdict.failure_keys) == J.encode(want.failure_keys),case.id)
    local missing = {}
    for n=0,s.section_count-1 do
        local id, reason = key(s,n), want.gaps[tostring(n)]
        assert(actual.support_gaps[id] == reason and (actual.measurements[id] == nil) == (reason ~= nil),id)
        if reason then missing[#missing+1] = id end
    end
    assert(J.encode(verdict.recollect_sections) == J.encode(missing),case.id..' recollection')
    local measured = actual.measurements[key(s,w.index)]
    for k, v in pairs(target.noisy_observation) do
        if type(v) == 'number' then assert(math.abs(measured[k]-v) < 5e-10,k)
        else assert(measured[k] == v,k) end
    end
    local norm = math.sqrt(want.covered)
    assert(math.abs(verdict.rmse[1]) < 5e-10 and math.abs(verdict.rmse[2]) < 5e-10
        and math.abs(verdict.rmse[3]-target.noisy_observation.rut_depth_mm/norm) < 5e-10
        and math.abs(verdict.rmse[4]-(target.noisy_observation.simulated_iri_m_per_km-1.2)/norm) < 5e-10)
end
print('GSA_MTA_FINALE_PAVEMENT_REPLAY_PASS two prepared sector verdicts')
