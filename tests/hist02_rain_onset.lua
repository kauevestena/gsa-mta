-- The shared calendar reference is independent of saved camera evidence.
local resource, fixture = assert(arg[1]), assert(arg[2])
for _, module in ipairs({'codec', 'science', 'platform', 'camera', 'quality', 'facades',
    'story_bundle', 'drainage'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end
local decode, starts = GSA.codec.decode, GSA.drainage.starts_original_rain
local file = assert(io.open(fixture, 'rb'))
local suite = decode(assert(file:read('*a')))
assert(file:close())
assert(suite.contract == 'hist-02-original-rain-onset')
assert(suite.unit == 'elapsed game-calendar seconds')
assert(#suite.cases == 11)
local seen = {}
for _, case in ipairs(suite.cases) do
    assert(not seen[case.id], case.id)
    seen[case.id] = true
    local before = GSA.codec.encode(case)
    assert(starts(case) == case.starts_rain, case.id)
    assert(GSA.codec.encode(case) == before, 'modified caller evidence')
    for _, count in ipairs({0, 1, 2, 24}) do
        local sample = {}
        for k, v in pairs(case) do sample[k] = v end
        sample.exposure_count = count
        for _, k in ipairs({'accepted_game_seconds', 'current_game_seconds', 'expiry_game_seconds'}) do
            sample[k] = sample[k] + 2 * 86400 + 3600
        end
        assert(starts(sample) == case.starts_rain, case.id .. ' shifted')
    end
end
assert(not starts(nil))
local witness = {mission='HIST-02', active=true, already_raining=false,
    accepted_game_seconds=79200, current_game_seconds=90000, expiry_game_seconds=93600}
assert(starts(witness))
for _, name in ipairs({'accepted_game_seconds', 'current_game_seconds', 'expiry_game_seconds'}) do
    local good = witness[name]
    for _, bad in ipairs({'90000', math.huge, 0/0, -1}) do
        witness[name] = bad
        assert(not starts(witness), name)
    end
    witness[name] = good
end
print('GSA_MTA_HIST02_ORIGINAL_RAIN_ONSET_PASS 11')
