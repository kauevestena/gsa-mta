local resource = assert(arg[1])
local notes = assert(io.open(assert(arg[2]), 'rb'))
local source = notes:read('*a')
notes:close()
local factions_notes = assert(io.open(assert(arg[4]), 'rb'))
local factions_source = factions_notes:read('*a')
factions_notes:close()
local park_notes = assert(io.open(assert(arg[5]), 'rb'))
local park_source = park_notes:read('*a')
park_notes:close()
dofile(resource .. '/core/codec.lua')
local news_file = assert(io.open(resource .. '/../../tests/fixtures/sao-datum-news.json', 'rb'))
local news = GSA.codec.decode(news_file:read('*a'))
news_file:close()
assert(news.station_id == 'radio_sao_datum_news' and news.speaker_id == 'anchor_lucas')
assert(news.original_revision == 'bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#news.bulletins == 3 and news.bulletins[1].id == 'radio_news_01_calm_city_act'
    and news.bulletins[2].id == 'radio_news_02_port_benchmarks'
    and news.bulletins[3].id == 'radio_news_03_open_cadastre')
local mark_file = assert(io.open(resource .. '/../../tests/fixtures/historical-geodesy-reference.json', 'rb'))
local marks = GSA.codec.decode(mark_file:read('*a'))
mark_file:close()
assert(marks.entry_id == 'geopedia_historical_geodesy' and marks.scope == 'read_only_reference')
assert(marks.source.original_revision == news.original_revision)
assert(marks.related_landmark_ids[1] == 'landmark_old_center_zero_stone'
    and marks.related_landmark_ids[2] == 'landmark_old_center_clock_tower')
local waterfront_file = assert(io.open(resource .. '/../../tests/fixtures/orla-tropica-radio.json', 'rb'))
local waterfront = GSA.codec.decode(waterfront_file:read('*a'))
waterfront_file:close()
assert(waterfront.station_id == 'radio_orla_tropica' and waterfront.speaker_id == 'dj_sol')
assert(waterfront.scope == 'read_only_transcripts' and #waterfront.programs == 3)
local timing_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-time-sync.json', 'rb'))
local original_timing = GSA.codec.decode(timing_file:read('*a'))
timing_file:close()
assert(original_timing.article_id == 'geopedia_time_sync' and original_timing.scope == 'read_only_reference')
assert(original_timing.source.original_revision == news.original_revision)
local voices_file = assert(io.open(resource .. '/../../tests/fixtures/campaign-mentor-voices.json', 'rb'))
local voices = GSA.codec.decode(voices_file:read('*a'))
voices_file:close()
assert(voices.scope == 'read_only_campaign_cues' and #voices.cues == 3)
assert(voices.source.original_revision == news.original_revision)
local dock_file = assert(io.open(resource .. '/../../tests/fixtures/port-foreman-cue.json', 'rb'))
local dock = GSA.codec.decode(dock_file:read('*a'))
dock_file:close()
assert(dock.scope == 'read_only_port_foreshadowing' and dock.cue.speaker_id == 'mestre_bastos')
assert(dock.source.original_revision == news.original_revision)
local track_file = assert(io.open(resource .. '/../../tests/fixtures/original-test-track-cue.json', 'rb'))
local track = GSA.codec.decode(track_file:read('*a'))
track_file:close()
assert(track.scope == 'read_only_test_track_dialogue' and track.cue.speaker_id == 'eng_arnaldo')
assert(track.source.original_revision == news.original_revision)
local field_file = assert(io.open(resource .. '/../../tests/fixtures/original-field-dispatch.json', 'rb'))
local field = GSA.codec.decode(field_file:read('*a'))
field_file:close()
assert(field.scope == 'read_only_field_dispatch' and #field.cues == 2)
assert(field.cues[1].speaker_id == 'radio_dispatch' and field.cues[1].program_id == 'activity_time_trial')
assert(field.cues[2].speaker_id == 'dona_clara' and field.cues[2].program_id == 'activity_landmark')
local workshop_file = assert(io.open(resource .. '/../../tests/fixtures/original-workshop-cues.json', 'rb'))
local workshop = GSA.codec.decode(workshop_file:read('*a'))
workshop_file:close()
assert(workshop.scope == 'read_only_workshop_dialogue' and workshop.source.original_revision == news.original_revision)
assert(#workshop.cues == 2 and workshop.cues[1].speaker_id == 'eng_arnaldo'
    and workshop.cues[2].speaker_id == 'eng_arnaldo')



assert(voices.cues[1].speaker_id == 'dona_clara' and voices.cues[2].speaker_id == 'eng_arnaldo'
    and voices.cues[3].speaker_id == 'inspetora_bia')
local helena_file = assert(io.open(resource .. '/../../tests/fixtures/geodesy-fm-original.json', 'rb'))
local helena = GSA.codec.decode(helena_file:read('*a'))
helena_file:close()
assert(helena.scope == 'read_only_original_technical_broadcast' and #helena.cues == 3)
assert(helena.source.original_revision == news.original_revision)
assert(helena.source.first_line == 673 and helena.source.last_line == 675)
for index, id in ipairs({'radio_geo_01_rtk_multipath','radio_geo_02_lever_arm','radio_geo_03_imu_zupt'}) do
    local cue = helena.cues[index]
    assert(cue.id == id and cue.speaker_id == 'host_prof_helena' and cue.program_id == 'radio_geodesia_fm')
end
local rack_file = assert(io.open(resource .. '/../../tests/fixtures/mount-revision-reference.json', 'rb'))
local rack = GSA.codec.decode(rack_file:read('*a'))
rack_file:close()
assert(rack.scope == 'prepared_reference_only' and rack.component == 'original_body_x_m')
assert(rack.source.original_revision == news.original_revision)
assert(#rack.revisions == 2 and #rack.cases == 4)
assert(rack.cases[1].sample_s == 12 and rack.cases[1].expected_revision == rack.revisions[1].id)
assert(rack.cases[2].sample_s == 24.999 and rack.cases[2].expected_revision == GSA.codec.null)
assert(rack.cases[3].sample_s == rack.revisions[2].effective_s and rack.cases[3].expected_revision == rack.revisions[2].id)
assert(rack.cases[4].sample_s == 26 and rack.cases[4].expected_abs_error_m == 0.60)
assert(not rack.revisions[1].needs_inspection and rack.revisions[2].needs_inspection)
local dmi_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-dmi-zupt.json', 'rb'))
local dmi = GSA.codec.decode(dmi_file:read('*a'))
dmi_file:close()
assert(dmi.scope == 'original_reference_not_mission_gate' and dmi.id == 'geopedia.dmi_zupt')
assert(dmi.source.original_revision == news.original_revision)
local drift_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-trajectory-drift.json', 'rb'))
local drift = GSA.codec.decode(drift_file:read('*a'))
drift_file:close()
assert(drift.scope == 'original_reference_not_mission_gate' and drift.id == 'geopedia.trajectory_drift')
assert(drift.source.original_revision == news.original_revision)
local bench_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-camera-calibration.json', 'rb'))
local bench = GSA.codec.decode(bench_file:read('*a'))
bench_file:close()
assert(bench.id == 'geopedia.camera_calibration' and bench.scope == 'original_reference_not_mission_gate')
assert(bench.source.original_revision == news.original_revision)
assert(bench.prepared_validation.minimum_training_poses == 3 and bench.prepared_validation.minimum_holdout_poses == 1)
local lidar_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-lidar-occlusion.json', 'rb'))
local lidar = GSA.codec.decode(lidar_file:read('*a'))
lidar_file:close()
assert(lidar.id == 'geopedia.lidar_occlusion' and lidar.scope == 'original_reference_not_mission_gate')
assert(lidar.source.original_revision == news.original_revision)
local nav_file = assert(io.open(resource .. '/../../tests/fixtures/original-navigation-overlay.json', 'rb'))
local navigation = GSA.codec.decode(nav_file:read('*a'))
nav_file:close()
assert(navigation.scope == 'original_city_transient_navigation_display_not_product_or_mission'
    and navigation.original_revision == news.original_revision and navigation.limits.capacity == 600)
local window, hidden, reload = navigation.cases[1], navigation.cases[2], navigation.cases[3]
assert(window.id == 'chronological-window' and hidden.id == 'hide-trace-without-stopping-sensors'
    and reload.id == 'reload-career-without-replaying-trace')
assert(window.first_retained_ms == window.last_retained_ms - (window.retained_points - 1) * navigation.limits.trail_interval_ms)
assert(window.first_retained_ms == 5100 and window.last_retained_ms == 65000)
assert(not hidden.overlay_visible and hidden.new_imu_epochs == 10 and hidden.displayed_points == 0)
assert(reload.retained_points_after == 0 and reload.saved_acquisition_changes == 0)
local preview_file = assert(io.open(resource .. '/../../tests/fixtures/original-lidar-preview-diagnostic.json', 'rb'))
local preview = GSA.codec.decode(preview_file:read('*a'))
preview_file:close()
assert(preview.scope == 'original_city_display_preview_not_scientific_acquisition'
    and preview.original_revision == news.original_revision and preview.display_capacity_points == 18000)
for _, row in ipairs(preview.profiles) do
    local per_channel = row.azimuths_per_scan * row.scan_hz
    assert(row.total_channels * per_channel == row.nominal_primary_rays_s)
    assert(math.ceil(row.total_channels / row.preview_channel_step) * per_channel == row.scheduled_preview_primary_rays_s)
end
for _, pair in ipairs(preview.witnesses) do
    assert(pair.before.cloud_visible ~= pair.after.cloud_visible
        and pair.before.acquisition_enabled == pair.after.acquisition_enabled
        and pair.before.buffered_display_points == pair.after.buffered_display_points)
end
local returns_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-lidar-returns.json', 'rb'))
local returns = GSA.codec.decode(returns_file:read('*a'))
returns_file:close()
assert(returns.id == 'geopedia.lidar_returns' and returns.scope == 'original_reference_not_mission_gate')
assert(returns.source.original_revision == news.original_revision)
local base_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-base-rtk-ppk.json', 'rb'))
local gnss_base = GSA.codec.decode(base_file:read('*a'))
base_file:close()
assert(gnss_base.id == 'geopedia.base_rtk_ppk' and gnss_base.scope == 'original_reference_not_mission_gate')
assert(gnss_base.source.original_revision == news.original_revision)
local dgnss_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-sky-dgnss.json', 'rb'))
local dgnss_note = GSA.codec.decode(dgnss_file:read('*a'))
dgnss_file:close()
assert(dgnss_note.id == 'geopedia.gnss_dgnss' and dgnss_note.scope == 'original_reference_not_mission_gate')
assert(dgnss_note.source.original_revision == news.original_revision)
local territory_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-territory-meter.json', 'rb'))
local territory_note = GSA.codec.decode(territory_file:read('*a'))
territory_file:close()
assert(territory_note.id == 'geopedia.territory_attention' and territory_note.scope == 'original_read_only_meter_reference')
assert(territory_note.source.original_revision == news.original_revision)
local check_note_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-control-check.json', 'rb'))
local check_note = GSA.codec.decode(check_note_file:read('*a'))
check_note_file:close()
assert(check_note.id == 'geopedia.control_vs_check' and check_note.scope == 'original_reference_not_mission_gate')
assert(check_note.source.original_revision == news.original_revision)
local coverage_note_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-field-coverage.json', 'rb'))
local coverage_note = GSA.codec.decode(coverage_note_file:read('*a'))
coverage_note_file:close()
assert(coverage_note.id == 'geopedia.coverage' and coverage_note.scope == 'original_reference_not_mission_gate')
assert(coverage_note.source.original_revision == news.original_revision)
local overlap_note_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-overlap.json', 'rb'))
local overlap_note = GSA.codec.decode(overlap_note_file:read('*a'))
overlap_note_file:close()
assert(overlap_note.id == 'geopedia.overlap' and overlap_note.scope == 'original_reference_not_mission_gate')
assert(overlap_note.source.original_revision == news.original_revision)
local frame_note_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-height-frame.json', 'rb'))
local frame_note = GSA.codec.decode(frame_note_file:read('*a'))
frame_note_file:close()
assert(frame_note.id == 'geopedia.height_frame' and frame_note.scope == 'original_reference_not_mission_gate')
assert(frame_note.source.original_revision == news.original_revision)
local exposure_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-exposure.json', 'rb'))
local exposure = GSA.codec.decode(exposure_file:read('*a'))
exposure_file:close()
assert(exposure.id == 'geopedia.exposure_blur' and exposure.scope == 'original_reference_not_mission_gate')
assert(exposure.source.original_revision == news.original_revision)
local privacy_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-privacy.json', 'rb'))
local privacy = GSA.codec.decode(privacy_file:read('*a'))
privacy_file:close()
assert(privacy.id == 'geopedia.privacy' and privacy.scope == 'original_reference_not_mission_gate')
assert(privacy.source.original_revision == news.original_revision)
local rmse_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-rmse.json', 'rb'))
local rmse = GSA.codec.decode(rmse_file:read('*a'))
rmse_file:close()
assert(rmse.id == 'geopedia.rmse' and rmse.scope == 'original_reference_not_mission_gate')
assert(rmse.source.original_revision == news.original_revision)
local bore_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-boresight.json', 'rb'))
local bore = GSA.codec.decode(bore_file:read('*a'))
bore_file:close()
assert(bore.id == 'geopedia.boresight' and bore.scope == 'original_reference_not_mission_gate')
assert(bore.source.original_revision == news.original_revision)
local imu_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-imu-ins.json', 'rb'))
local imu = GSA.codec.decode(imu_file:read('*a'))
imu_file:close()
assert(imu.id == 'geopedia.imu_ins' and imu.scope == 'original_reference_not_mission_gate')
assert(imu.source.original_revision == news.original_revision)
local lever_file = assert(io.open(resource .. '/../../tests/fixtures/geopedia-lever-arm.json', 'rb'))
local lever = GSA.codec.decode(lever_file:read('*a'))
lever_file:close()
assert(lever.id == 'geopedia.lever_arm' and lever.scope == 'original_reference_not_mission_gate')
assert(lever.source.original_revision == news.original_revision)
local phone_file = assert(io.open(resource .. '/../../tests/fixtures/dispatch-payphone.json', 'rb'))
local phone = GSA.codec.decode(phone_file:read('*a'))
phone_file:close()
assert(phone.scope == 'original_procedural_dispatch_reference_only' and phone.id == 'dispatch_payphone')
assert(phone.source.original_revision == news.original_revision)
assert(table.concat(phone.district_ids, ',') == 'old_center,port,waterfront,serra')
local evidence_file = assert(io.open(assert(arg[3]), 'rb'))
local evidence = GSA.codec.decode(evidence_file:read('*a'))
evidence_file:close()
assert(evidence.suite == 'hist-01-image-coverage/0.1.0')
local witness = assert(evidence.probes['area-passes-id-missing'])
assert(witness.coverage_passed and not witness.all_facades_passed)
assert(witness.covered_area_m2 == 304 and witness.missing_facade_ids[1] == 'facade_20')

dofile(resource .. '/core/science.lua')
dofile(resource .. '/core/camera.lua')
local player, parked, chat, handler = {}, {}, {}, nil
function isElement(x) return x == player or x == parked end
function getElementType(x) return x == player and 'player' or 'vehicle' end
function outputChatBox(line, who)
    assert(who == player and #line < 200, line)
    chat[#chat + 1] = line
end
function addCommandHandler(name, fn)
    assert(name == 'gsageopedia' and handler == nil)
    handler = fn
end
function getPlayerAccount() error('Geopédia cannot read player data') end
function setAccountData() error('Geopédia cannot change player data') end
dofile(resource .. '/server/survey_geopedia.lua')

local function command(topic, lang, n)
    chat = {}
    handler(player, 'gsageopedia', topic, lang)
    assert(#chat == n, tostring(topic))
end
local function contains(i, line)
    assert(chat[i]:find(line, 1, true), chat[i])
end
local S = GSA.science
local engine, heights = S.to_engine, S.heights
local observed = {engine = 0, heights = 0}
local triangulate = GSA.camera.triangulate
local camera_calls = 0
function GSA.camera.triangulate(a,b)
    camera_calls = camera_calls + 1
    local value, reason = triangulate(a,b)
    if camera_calls % 2 == 1 then
        assert(not value and reason == 'coincident_views')
    else
        assert(value and math.abs(value.enu_m[1]) < 1e-10 and math.abs(value.enu_m[2]) < 1e-10
            and math.abs(value.enu_m[3]) < 1e-10 and value.ray_separation_m < 1e-10)
    end
    return value, reason
end
function S.to_engine(p)
    observed.engine = observed.engine + 1
    return engine(p)
end
function S.heights(p)
    observed.heights = observed.heights + 1
    return heights(p)
end
for _, lang in ipairs({'en','pt-BR'}) do
    command('FRAME',lang,3)
    local title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title,1,true))
    contains(2, 'EPSG')
    contains(3, 'A ')
    contains(3, '[0.0, 0.0, 12.5] m')
    contains(3, '[100.0, 200.0, 12.5] m')
    local frames = observed.engine
    command('heights',lang,4)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title,1,true))
    contains(2,'112.500 m')
    for _, value in ipairs({'10.000','102.500','10.200','102.300'}) do
        contains(3,value)
        assert(source:find(value,1,true))
    end
    contains(4,'0.200 m')
    assert(observed.engine == frames + 2)
    command('checks',lang,3)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title,1,true))
    contains(3,lang == 'en' and 'cannot also count' or 'não pode ser')
    command('coverage', lang, 4)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title, 1, true))
    contains(3, ('%d/80'):format(witness.covered_cell_count))
    contains(3, ('%d%%'):format(math.floor(witness.coverage_fraction * 100 + 0.5)))
    contains(3, ('%d/20'):format(witness.observed_facade_count))
    contains(4, lang == 'en' and 'check fails' or 'exigidas falha')
    command('overlap', lang, 4)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title, 1, true))
    contains(2, '2 Hz')
    contains(3, '6 m/s: 70%. 8 m/s: 60%. 10 m/s: 50%.')
    for _,value in ipairs({'70%', '60%', '50%'}) do assert(source:find(value, 1, true)) end
    contains(4, lang == 'en' and 'not zero measured overlap' or 'igual a zero')
    command('relative', lang, 5)
    contains(2, 'horizontal')
    contains(3, lang == 'en' and 'width 2.50 m, height +0.15 m. Combined error 0.000 m.' or
        'largura 2,50 m, altura +0,15 m. Erro combinado 0,000 m.')
    contains(4, lang == 'en' and 'width 2.50 m, height -0.15 m. Error 0.212 m exceeds 0.20 m.' or
        'largura 2,50 m, altura -0,15 m. Erro 0,212 m supera 0,20 m.')
    contains(5, lang == 'en' and 'would not approve' or 'não basta')

    command('timing', lang, 5)
    title = chat[1]:match('^%[GSA Geopédia%] (.+)$')
    assert(source:find(title, 1, true))
    contains(2, lang == 'en' and 'No usable pose outside' or 'não há pose utilizável')
    contains(3, lang == 'en' and '+0.20 m at 10 m/s; +0.10 m at 5 m/s' or
        '+0,20 m a 10 m/s; +0,10 m a 5 m/s')
    contains(4, lang == 'en' and '+0.20 m at either speed' or '+0,20 m nas duas velocidades')
    contains(5, lang == 'en' and 'does not establish the cause' or 'não identificam a causa')

    command('factions', lang, 7)
    local faction_locale = lang == 'en' and 'en-US' or 'pt-BR'
    local factions = assert(io.open(resource .. '/../../tests/fixtures/sao-datum-faction-catalog.json', 'rb'))
    local roster = assert(GSA.codec.decode(factions:read('*a')))
    factions:close()
    assert(roster.scope == 'fictional_faction_catalog_only' and #roster.factions == 5)
    assert(roster.source.original_revision == news.original_revision)
    assert(roster.neighborhood_permission.faction == false
        and roster.neighborhood_permission.scope == 'applicable_contract_and_territory')
    for i, row in ipairs(roster.factions) do
        local label = row.name[faction_locale]
        local prefix = '[GSA Geopédia] ' .. label .. ': '
        assert(chat[i + 1]:sub(1, #prefix) == prefix and #chat[i + 1] > #prefix)
        assert(factions_source:find('| ' .. label .. ' |', 1, true))
        assert(row.id ~= roster.neighborhood_permission.id)
    end
    contains(4, '1974')
    contains(7, lang == 'en' and 'not a faction' or 'não é uma facção')
    contains(7, lang == 'en' and 'contract-specific' or 'do contrato')

    command('field-dispatch', lang, 4)
    local field_locale = lang == 'en' and 'en-US' or 'pt-BR'
    local speakers = lang == 'en' and {'Radio Dispatch', 'Dona Clara'} or {'Rádio Despacho', 'Dona Clara'}
    for i, cue in ipairs(field.cues) do
        assert(chat[i + 1] == '[GSA Geopédia] ' .. speakers[i] .. ': ' .. cue.text[field_locale])
    end
    contains(4, lang == 'en' and 'not the RTK fix timer' or 'não para a fixação RTK')

    command('workshop-voices', lang, 4)
    contains(1, 'Arnaldo')
    local workshop_locale = lang == 'en' and 'en-US' or 'pt-BR'
    for i, cue in ipairs(workshop.cues) do
        assert(chat[i + 1] == '[GSA Geopédia] ' .. cue.text[workshop_locale])
    end
    contains(4, lang == 'en' and 'No fit, calibration or payment' or 'Não ajusta, calibra nem cobra')

    command('test-track', lang, 3)
    contains(1, 'Arnaldo')
    assert(chat[2] == '[GSA Geopédia] ' .. track.cue.text[lang == 'en' and 'en-US' or 'pt-BR'])
    contains(3, lang == 'en' and 'does not prove the calibration is observable' or 'não prova a observabilidade')

    command('port-foreman', lang, 3)
    contains(1, 'Mestre Bastos')
    assert(chat[2] == '[GSA Geopédia] ' .. dock.cue.text[lang == 'en' and 'en-US' or 'pt-BR'])
    contains(3, lang == 'en' and 'does not start an encounter or change your mode' or 'Não inicia um encontro nem muda o modo')

    command('radio', lang, 4)
    contains(1, lang == 'en' and 'Geodesy FM | Professor Helena' or 'Geodésia FM | Professora Helena')
    for i = 2, 4 do
        local line = assert(chat[i]:match('^%[GSA Geopédia%] (.+)$'))
        assert(factions_source:find(line, 1, true))
    end
    contains(2, 'GNSS')
    contains(4, lang == 'en' and 'alone does not prove' or 'sozinho não comprova')
    local known_camera = camera_calls
    command('NEWS', lang, 7)
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    local anchor = lang == 'en' and 'Anchor Lucas' or 'Locutor Lucas'
    local function exact(i, expected) assert(chat[i] == '[GSA Geopédia] ' .. expected, chat[i]) end
    exact(1, news.station[locale] .. ' | ' .. anchor)
    for i, bulletin in ipairs(news.bulletins) do
        exact(2*i, bulletin.headline[locale])
        exact(2*i+1, bulletin.text[locale])
    end
    assert(camera_calls == known_camera)
    command('RADIO-ORIGINAL', lang, 5)
    exact(1, helena.station[locale] .. ' | ' .. helena.host[locale])
    for i, cue in ipairs(helena.cues) do
        exact(i + 1, cue.text[locale])
    end
    contains(5, lang == 'en' and 'alone does not prove a stop' or 'não comprova uma parada')
    contains(5, lang == 'en' and 'not an error formula' or 'não é uma fórmula de erro')
    assert(camera_calls == known_camera)
    command('WATERFRONT', lang, 5)
    exact(1, waterfront.station[locale] .. ' | DJ Sol')
    for i, program in ipairs(waterfront.programs) do
        exact(i + 1, program.transcript[locale])
    end
    exact(5, waterfront.archive_note[locale])
    assert(camera_calls == known_camera)
    command('TIMING-NOTE', lang, 5)
    for i, field in ipairs({'title','example','unit_effect','model_limit'}) do
        exact(i, original_timing.text[locale][field])
    end
    exact(5, original_timing.display_note[locale])
    assert(camera_calls == known_camera)
    command('MENTORS', lang, 5)
    exact(1, lang == 'en' and 'São Datum campaign voices' or 'Vozes da campanha de São Datum')
    local voices_names = {'Dona Clara', 'Arnaldo', lang == 'en' and 'Inspector Bia' or 'Inspetora Bia'}
    for i, cue in ipairs(voices.cues) do
        exact(i + 1, voices_names[i] .. ': ' .. cue.text[locale])
    end
    contains(5, lang == 'en' and 'does not accept a job' or 'não aceita contrato')
    assert(camera_calls == known_camera)
    command('RACK-HISTORY', lang, 5)
    local function local_value(value, pattern)
        local formatted = pattern:format(value)
        if locale == 'pt-BR' then formatted = formatted:gsub('%.', ',') end
        return formatted:gsub('^%-', '−')
    end
    exact(1, lang == 'en' and 'Camera mount history' or 'Histórico da montagem da câmera')
    contains(2, tostring(rack.revisions[1].effective_s) .. ' s')
    contains(2, local_value(rack.revisions[1].physical_m, '%+.2f') .. ' m')
    contains(2, lang == 'en' and 'body X, not map East' or 'eixo X do veículo, não no Leste do mapa')
    contains(3, tostring(rack.cases[1].sample_s) .. ' s')
    contains(3, local_value(rack.cases[2].sample_s, '%.3f') .. ' s')
    contains(3, lang == 'en' and 'keeps slot A’s original revision' or 'mantém a revisão do suporte A')
    contains(4, tostring(rack.revisions[2].effective_s) .. ' s')
    contains(4, local_value(rack.revisions[2].physical_m, '%+.2f') .. ' m')
    contains(4, local_value(rack.revisions[2].estimated_m, '%+.2f') .. ' m')
    contains(5, tostring(rack.cases[4].sample_s) .. ' s')
    contains(5, local_value(rack.cases[4].expected_abs_error_m, '%.2f') .. ' m')
    contains(5, lang == 'en' and 'not survey RMSE' or 'não é o RMSE do levantamento')
    assert(camera_calls == known_camera)
    command('MARKS', lang, 5)
    for i, field in ipairs({'title','example','unit_effect','model_limit'}) do
        exact(i, marks.article[field][locale])
    end
    contains(5, lang == 'en' and 'does not count as a visit' or 'não registra uma visita')
    assert(camera_calls == known_camera)
    command('parksprint', lang, 6)
    local park_title = assert(chat[1]:match('^%[GSA Geopédia%] (.+)$'))
    assert(park_source:find(park_title, 1, true))
    for _, token in ipairs({'200 m','±5°','95','94','20 s','24 s','Coords'}) do
        assert(park_source:find(token, 1, true), token)
        local seen = false
        for i = 2, #chat do if chat[i]:find(token, 1, true) then seen = true end end
        assert(seen, token)
    end
    contains(6, lang == 'en' and 'not a playable sprint' or 'não inicia uma prova')
    assert(camera_calls == known_camera)
    command('parallax', lang, 5)
    contains(2, '0/1')
    contains(3, '0/1')
    contains(4, '3 m')
    contains(4, '1/1')
    contains(5, '5°')
    contains(5, lang == 'en' and 'in front of both' or 'à frente das duas')


end
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('DMI-ZUPT', lang, 5)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. dmi.article[field][locale])
    end
    contains(5, lang == 'en' and 'does not log a tunnel stop' or 'não registra uma parada no túnel')
end
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('DRIFT', lang, 6)
    local prefix = '[GSA Geopédia] '
    for index, field in ipairs({'title', 'example', 'unit_effect'}) do
        assert(chat[index] == prefix .. drift.article[field][locale])
    end
    assert(chat[4] .. ' ' .. chat[5]:sub(#prefix + 1) == prefix .. drift.article.model_limit[locale])
    contains(6, lang == 'en' and 'does not change a GNSS fix' or 'não altera uma solução GNSS')
end
command('drift',nil,6); contains(1, drift.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('DISPATCH-PHONE', lang, 6)
    contains(1, lang == 'en' and 'Original dispatch payphone archive' or 'Arquivo original do orelhão de despacho')
    local row = phone.localized[locale]
    for index, field in ipairs({'speaker', 'beacon', 'prompt', 'unavailable'}) do
        assert(chat[index + 1]:sub(-#row[field]) == row[field])
    end
    contains(6, lang == 'en' and 'not MTA controls or live offers' or 'não comandos nem ofertas do MTA')
end
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('LIDAR-OCCLUSION', lang, 5)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. lidar.article[field][locale])
    end
    contains(5, lang == 'en' and 'does not record a pass' or 'não registra uma passada')
end
command('lidar-occlusion', nil, 5); contains(1, lidar.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('CAMERA-BENCH', lang, 5)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. bench.article[field][locale])
    end
    local demo = bench.prepared_validation
    local px = ('%.3f'):format(demo.cases[1].expected_rmse_px)
    local cap = ('%.2f'):format(demo.maximum_holdout_rmse_px)
    if lang == 'pt' then px = px:gsub('%.', ','); cap = cap:gsub('%.', ',') end
    contains(5, px .. ' px')
    contains(5, cap .. ' px')
    contains(5, lang == 'en' and 'does not calibrate' or 'não calibra')
end
command('camera-bench', nil, 5); contains(1, bench.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('LIDAR-RETURNS', lang, 5)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. returns.article[field][locale])
    end
    for _, distance in ipairs(returns.teaching_example.accepted_ranges_m) do
        contains(5, ('%d m'):format(distance))
    end
    for _, energy in ipairs(returns.teaching_example.residual_energy_after_vegetation) do
        local s = ('%.2f'):format(energy)
        if lang == 'pt' then s = s:gsub('%.', ',') end
        contains(5, s)
    end
    contains(5, lang == 'en' and 'does not record a scan' or 'não registra uma varredura')
end
for _, lang in ipairs({'en', 'pt'}) do
    command('LIDAR-PREVIEW', lang, 5)
    local english = lang == 'en'
    local function grouped(n)
        local part = tostring(n)
        return part:sub(1, -4) .. (english and ',' or '.') .. part:sub(-3)
    end
    for _, row in ipairs(preview.profiles) do
        contains(2, 'L' .. row.grade .. ' ' .. grouped(row.nominal_primary_rays_s)
            .. ' / ' .. grouped(row.scheduled_preview_primary_rays_s))
    end
    contains(3, english and '8 of 32 channels' or '8 de 32 canais')
    contains(4, grouped(preview.display_capacity_points))
    contains(4, english and 'not acquisition' or 'não a aquisição')
    contains(5, english and 'does not run a scanner' or 'não aciona um scanner')
end
for _, lang in ipairs({'en', 'pt'}) do
    command('NAVIGATION-MAP', lang, 5)
    local english = lang == 'en'
    contains(2, english and 'triangle' or 'triângulo')
    contains(2, '±1σ')
    contains(2, english and 'not a confidence ellipse' or 'não uma elipse de confiança')
    contains(3, tostring(navigation.limits.capacity))
    contains(3, tostring(1000 / navigation.limits.trail_interval_ms):gsub('%.0$', '') .. ' Hz')
    contains(3, english and '5.1 through 65.0 s' or '5,1 a 65,0 s')
    contains(4, english and 'does not stop the sensors' or 'não desliga os sensores')
    contains(4, english and 'keeps saved observations' or 'mantém as observações salvas')
    contains(5, english and 'does not start a navigation rig' or 'não inicia o sistema de navegação')
end
command('navigation-map', nil, 5); contains(1, 'reading the original city map')
local init_file = assert(io.open(resource .. '/../../tests/fixtures/original-navigation-initialization.json', 'rb'))
local init = GSA.codec.decode(init_file:read('*a'))
init_file:close()
assert(init.scope == 'original_city_navigation_initialization_not_shared_rtk_or_mission'
    and init.original_revision == news.original_revision and init.earlier_fix_age_limit_ms == 1000)
assert(#init.cases == 4)
for i, expected in ipairs({'waiting_velocity', 'waiting_heading', 'running', 'waiting_velocity'}) do
    local row = init.cases[i]
    local earlier, current = row.earlier_fix, row.current_fix
    local dt = earlier ~= GSA.codec.null and current.time_ms - earlier.time_ms or 0
    local status = row.heading_time_ms ~= current.time_ms and 'waiting_heading'
        or ((dt > 0 and dt <= init.earlier_fix_age_limit_ms) and 'running' or 'waiting_velocity')
    assert(status == expected and row.status == expected)
    if status == 'running' then
        for axis = 1, 3 do
            assert(1000 * (current.enu_m[axis] - earlier.enu_m[axis]) / dt == row.velocity_enu_mps[axis])
        end
    else
        assert(row.velocity_enu_mps == GSA.codec.null)
    end
end
for _, lang in ipairs({'en', 'pt'}) do
    command('NAVIGATION-START', lang, 6)
    local english = lang == 'en'
    contains(2, english and 'share an epoch' or 'mesma época')
    contains(2, english and '1.00 physical second' or '1,00 segundo físico')
    contains(3, '[' .. table.concat(init.cases[3].velocity_enu_mps, ', ') .. '] m/s')
    contains(4, english and '1.01 s-old fix is stale' or '1,01 s atrás é antiga demais')
    contains(4, english and 'waits for heading' or 'espera o rumo')
    contains(5, english and 'dual-antenna van' or 'van de duas antenas')
    contains(6, english and 'does not start sensors' or 'não inicia sensores')
    contains(6, english and 'obtain an RTK fix' or 'não obtém RTK fixo')
    contains(6, english and 'change the shared timer' or 'não muda o temporizador compartilhado')
end
command('navigation-start', nil, 6); contains(1, 'starting the original city estimate')

command('lidar-preview', nil, 5); contains(1, 'what the city preview counts')
command('lidar-returns', nil, 5); contains(1, returns.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('GNSS-BASE', lang, 8)
    for index, field in ipairs({'title', 'example', 'unit_effect'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. gnss_base.article[field][locale])
    end
    local prefix = '[GSA Geopédia] '
    assert(chat[4]:sub(#prefix + 1) .. ' ' .. chat[5]:sub(#prefix + 1) == gnss_base.article.model_limit[locale])
    local shared_note = table.concat({chat[6]:sub(#prefix + 1), chat[7]:sub(#prefix + 1), chat[8]:sub(#prefix + 1)}, ' ')
    assert(shared_note == gnss_base.shared_rule.notes[locale])
end
command('gnss-base', nil, 8); contains(1, gnss_base.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('LEVER-ARM', lang, 5)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. lever.article[field][locale])
    end
    local sample = lever.teaching_example.cases
    local first = ('%.2f'):format(sample[1].offset_enu_m[1])
    local second = ('%.2f'):format(sample[2].offset_enu_m[2])
    if lang == 'pt' then first = first:gsub('%.', ','); second = second:gsub('%.', ',') end
    contains(5, first .. (lang == 'en' and ' m East' or ' m a Leste'))
    contains(5, second .. (lang == 'en' and ' m North' or ' m ao Norte'))
    contains(5, ('+%d'):format(sample[2].map_yaw_degrees))
    contains(5, lang == 'en' and 'does not calibrate' or 'não calibra')
end
command('lever-arm', nil, 5); contains(1, lever.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('IMU-INS', lang, 7)
    for index, field in ipairs({'title', 'example', 'unit_effect'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. imu.article[field][locale])
    end
    local limit_first = assert(chat[4]:match('^%[GSA Geopédia%] (.+)$'))
    local limit_second = assert(chat[5]:match('^%[GSA Geopédia%] (.+)$'))
    assert(limit_first .. ' ' .. limit_second == imu.article.model_limit[locale])
    local example = imu.teaching_example
    local bias = ('+%.2f'):format(example.gyro_bias_rad_s)
    if lang == 'pt' then bias = bias:gsub('%.', ',') end
    contains(6, bias .. ' rad/s')
    for i = 2, 3 do
        local data = example.cases[i]
        local value = ('+%.2f'):format(data.yaw_error_rad)
        if lang == 'pt' then value = value:gsub('%.', ',') end
        contains(6, value .. ' rad')
        contains(6, ('%d s'):format(data.elapsed_s))
    end
    contains(7, lang == 'en' and 'not a shared reconstruction rule' or 'não é uma regra de reconstrução compartilhada')
end
command('imu-ins', nil, 7); contains(1, imu.article.title['en-US'])
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('BORESIGHT', lang, 6)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. bore.article[field][locale])
    end
    local sample = bore.teaching_example
    local value = ('%.2f'):format(sample.lateral_offset_m)
    if lang == 'pt' then value = value:gsub('%.', ',') end
    contains(3, ('%d m'):format(sample.target_range_m))
    contains(3, value .. ' m')
    assert(sample.normal_sets[1].expected_determinant > 0 and sample.normal_sets[2].expected_determinant == 0)
    contains(5, lang == 'en' and 'lack a vertical normal component' or 'não têm componente vertical')
    contains(6, lang == 'en' and 'does not fit or validate' or 'Não ajusta nem valida')
end
command('boresight', nil, 6); contains(1, bore.article.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('RMSE', lang, 6)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. rmse.article[field][locale])
    end
    local sum = 0
    for _, error in ipairs(rmse.teaching_example.cases[1].independent_errors_enu_m) do
        sum = sum + error[1]^2 + error[2]^2 + error[3]^2
    end
    local value = ('%.3f m'):format(math.sqrt(sum/3))
    if lang == 'pt' then value = value:gsub('%.', ',') end
    contains(5, value)
    contains(6, lang == 'en' and 'only two checks' or 'só duas checagens')
end
command('rmse', nil, 6); contains(1, rmse.article.title['en-US'])

-- Reading the lesson never touches any images, files or player/account records.
for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    local old_open = io.open
    io.open = function() error('Geopédia cannot open data during a command') end
    command('PRIVACY', lang, 6)
    io.open = old_open
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. privacy.article[field][locale])
    end
    local demo = privacy.teaching_example
    contains(5, ('%d×%d'):format(demo.width_px, demo.height_px))
    contains(5, 'RGB(' .. table.concat(demo.derived_fill_rgb, ',') .. ')')
    for i, pair in ipairs(demo.authorized_zero_based_pixels) do
        contains(5, ('(%d,%d)'):format(pair[1], pair[2]))
        assert(pair[2] * demo.width_px + pair[1] == demo.expected_changed_indices[i])
    end
    assert(demo.raw_source_changes == 0)
    contains(6, lang == 'en' and 'raw image stay unchanged' or 'imagem bruta não mudam')
    contains(6, lang == 'en' and 'never edits an image' or 'não edita imagens')
end
command('privacy', nil, 6); contains(1, privacy.article.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('EXPOSURE', lang, 6)
    for index, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[index] == '[GSA Geopédia] ' .. exposure.article[field][locale])
    end
    local demo = exposure.teaching_example
    assert(demo.scope == 'shared_facade_translational_blur_excerpt' and demo.fixture == 'mms-facade/0.3.0')
    for _, example in ipairs(demo.cases) do
        local calc = demo.fx_px * math.abs(example.eastward_mps) * demo.exposure_s / demo.forward_range_m
        assert(math.abs(calc - example.expected_blur_px) < 1e-10)
        assert((calc <= demo.blur_cap_px) == example.passes_blur_gate)
        local value = ('%.2f px'):format(calc)
        contains(5, lang == 'en' and value or value:gsub('%.', ','))
        contains(5, ('%d m/s'):format(example.eastward_mps))
    end
    contains(5, ('%d px'):format(demo.blur_cap_px))
    contains(6, lang == 'en' and 'does not approve' or 'não aprova')
end
command('exposure', nil, 6); contains(1, exposure.article.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local loc = lang == 'en' and 'en-US' or 'pt-BR'
    command('FRAME-HEIGHT-NOTE', lang, 9)
    local index = 0
    for _, section in ipairs({'datum_projection', 'heights'}) do
        for _, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
            index = index + 1
            assert(chat[index] == '[GSA Geopédia] ' .. frame_note.articles[section][field][loc])
        end
    end
    for _, sample in ipairs(frame_note.teaching_example.cases) do
        local h = ('%.3f m'):format(sample.expected_orthometric_m)
        local u = ('%.1f m'):format(sample.expected_local_enu_m[3])
        contains(9, lang == 'en' and h or h:gsub('%.', ','))
        contains(9, lang == 'en' and u or u:gsub('%.', ','))
        assert(math.abs(sample.absolute_enu_m[3] - sample.geoid_undulation_m - sample.expected_orthometric_m) < 1e-10)
    end
end
command('frame-height-note', nil, 9); contains(1, frame_note.articles.datum_projection.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local loc = lang == 'en' and 'en-US' or 'pt-BR'
    command('OVERLAP-NOTE', lang, 7)
    for i, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[i] == '[GSA Geopédia] ' .. overlap_note.article[field][loc])
    end
    local outcomes = overlap_note.teaching_example.cases
    assert(outcomes[1].has_sufficient_geometry and outcomes[1].intersection_m2/outcomes[1].larger_footprint_m2 == outcomes[1].reported_overlap)
    contains(5, ('%d m²'):format(outcomes[1].intersection_m2))
    contains(5, ('%d m²'):format(outcomes[1].larger_footprint_m2))
    contains(5, ('%d%%'):format(outcomes[1].reported_overlap * 100))
    assert(outcomes[2].has_sufficient_geometry and outcomes[2].reported_overlap == 0 and not outcomes[3].has_sufficient_geometry)
    assert(outcomes[3].reported_overlap == GSA.codec.null)
    contains(6, '0%')
    contains(6, lang == 'en' and 'insufficient geometry' or 'falta geometria')
end
command('overlap-note', nil, 7); contains(1, overlap_note.article.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local loc = lang == 'en' and 'en-US' or 'pt-BR'
    command('COVERAGE-NOTE', lang, 6)
    for i, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[i] == '[GSA Geopédia] ' .. coverage_note.article[field][loc])
    end
    local demo = coverage_note.teaching_example
    assert(demo.scope == 'existing_HIST01_accepted_image_evidence_only')
    assert(demo.area_check_passes and not demo.facade_inventory_passes)
    assert(demo.covered_m2 == witness.covered_area_m2 and demo.observed_facades == witness.observed_facade_count)
    contains(5, ('%d/%d'):format(demo.covered_cells, demo.required_support_cells))
    contains(5, ('%d/%d m²'):format(demo.covered_m2, demo.required_support_m2))
    contains(5, ('%d%%'):format(demo.coverage_fraction * 100))
    contains(6, ('%d/%d'):format(demo.observed_facades, demo.required_facades))
    contains(6, lang == 'en' and 'neither assesses photos' or 'não avalia fotos')
end
command('coverage-note', nil, 6); contains(1, coverage_note.article.title['en-US'])


for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('CHECKS-NOTE', lang, 6)
    for i, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[i] == '[GSA Geopédia] ' .. check_note.article[field][locale])
    end
    local witness = check_note.teaching_example
    assert(witness.scope == 'synthetic_east_only_control_checkpoint_provenance')
    assert(#witness.checkpoints == 3 and witness.remaining_independent_count == 2)
    assert(witness.control.id ~= witness.misused_checkpoint_id)
    local expected = ('%.3f'):format(witness.independent_rmse_m)
    local biased = ('%.3f'):format(witness.misleading_in_sample_rmse_m)
    if lang == 'pt' then expected = expected:gsub('%.', ','); biased = biased:gsub('%.', ',') end
    contains(5, expected .. ' m')
    contains(6, biased .. ' m')
    contains(6, lang == 'en' and 'Only two checks are still independent' or 'Restam apenas dois independentes')
end
command('checks-note', nil, 6); contains(1, check_note.article.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('TERRITORY-METER', lang, 6)
    for i, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[i] == '[GSA Geopédia] ' .. territory_note.article[field][locale])
    end
    local witness = territory_note.teaching_example
    assert(witness.scope == 'original_display_vs_pending_activity_only')
    assert(witness.meter_cases[5].score == 59.99 and witness.meter_cases[5].level == 2)
    assert(witness.meter_cases[6].score == 60 and witness.meter_cases[6].level == 3)
    local normal, calm = witness.calm_pair[1], witness.calm_pair[2]
    assert(not normal.calm and calm.calm and normal.recorded_score == calm.recorded_score)
    assert(normal.displayed_level == calm.displayed_level and calm.interruption == 'suppressed')
    contains(5, lang == 'en' and '59.99 is level 2' or '59,99 fica no nível 2')
    contains(6, lang == 'en' and 'Neither the meter nor this reading supplies survey permission' or 'não concedem permissão de levantamento')
end
command('territory-meter', nil, 6); contains(1, territory_note.article.title['en-US'])

for _, lang in ipairs({'en', 'pt'}) do
    local locale = lang == 'en' and 'en-US' or 'pt-BR'
    command('DGNSS-SKY', lang, 6)
    for i, field in ipairs({'title', 'example', 'unit_effect', 'model_limit'}) do
        assert(chat[i] == '[GSA Geopédia] ' .. dgnss_note.article[field][locale])
    end
    local example = dgnss_note.teaching_example
    assert(example.scope == 'original_DGNSS_component_sigma_and_window_only')
    assert(example.horizontal_baseline_m == 3000 and example.per_component_decorrelation_sigma_m == 0.06)
    assert(example.corrected_e_error_with_zero_residual_draw_m == 0.3)
    assert(example.window_cases[2].in_window and example.window_cases[3].in_window)
    assert(not example.window_cases[1].in_window and not example.window_cases[4].in_window)
    contains(5, lang == 'en' and '0.06 m standard deviation' or 'desvio padrão de 0,06 m')
    contains(6, lang == 'en' and '+0.30 m of local multipath' or '+0,30 m de multicaminhamento local')
    contains(6, ('%d–%d s'):format(example.window_s[1], example.window_s[2]))
end
command('dgnss-sky', nil, 6); contains(1, dgnss_note.article.title['en-US'])

local localized_radio_file = assert(io.open(resource .. '/../../tests/fixtures/original-radio-locales.json', 'rb'))
local localized_radio = GSA.codec.decode(localized_radio_file:read('*a'))
localized_radio_file:close()
assert(localized_radio.scope == 'read_only_localization_archive_not_campaign_broadcast' and #localized_radio.stations == 3)
for i, alias in ipairs({'radio-geodesy-short','radio-multipath','radio-carrier'}) do
    local station = localized_radio.stations[i]
    for _, locale in ipairs({{'en','en-US'},{'pt-br','pt-BR'}}) do
        command(alias, locale[1], 5)
        assert(chat[1] == '[GSA Geopédia] ' .. station.label.text[locale[2]])
        for row, cue in ipairs(station.cues) do
            assert(chat[row + 1] == '[GSA Geopédia] ' .. cue.text[locale[2]], alias .. ':' .. cue.key)
        end
        if alias == 'radio-multipath' then contains(5,'2 km') end
    end
end

assert(observed.heights == 4 and observed.engine == 8 and camera_calls == 4)
for _, args in ipairs({{}, {'drift', 'es'}, {'unknown', 'en'}}) do
    command(args[1], args[2], 6)
    contains(1, 'frame|heights|checks|coverage|overlap|relative|parallax|timing|factions|radio|news|parksprint|marks|waterfront|rmse|frame-height-note|coverage-note|checks-note|territory-meter')
    contains(2, 'timing-note|mentors|radio-original|dmi-zupt|drift|navigation-map|dispatch-phone|lidar-occlusion|lidar-returns|lidar-preview|gnss-base|dgnss-sky [en|pt]')
    contains(3, 'rack-history|camera-bench|lever-arm|imu-ins|boresight|privacy|exposure|overlap-note|navigation-start [en|pt]')
    contains(4, 'radio-geodesy-short|radio-multipath|radio-carrier [en|pt]')
    contains(5, 'field-dispatch|workshop-voices|test-track|port-foreman [en|pt]')
    contains(6, '/gsafactionidentity [id] [en|pt]')
end
chat = {}
handler(false,'gsageopedia','frame')
handler(parked,'gsageopedia','heights')
assert(#chat == 0)
print('GSA_MTA_SURVEY_GEOPEDIA_PASS')
print('GSA_MTA_ORIGINAL_DIALOGUE_DISCOVERY_PASS 4')
print('GSA_MTA_GEOPEDIA_FIELD_COVERAGE_PASS')
print('GSA_MTA_GEOPEDIA_OVERLAP_PASS')
print('GSA_MTA_GEOPEDIA_SIDEWALK_RELATIVE_PASS 2')
print('GSA_MTA_GEOPEDIA_CAMERA_PARALLAX_PASS 3')
print('GSA_MTA_GEOPEDIA_TIME_SYNC_PASS 2')
print('GSA_MTA_GEOPEDIA_FACTIONS_PASS 5')
print('GSA_MTA_SHARED_FACTION_CATALOG_PASS 10')
print('GSA_MTA_GEODESY_FM_TRANSCRIPTS_PASS 3')
print('GSA_MTA_SAO_DATUM_NEWS_TRANSCRIPTS_PASS 3')
print('GSA_MTA_GEOPEDIA_PARK_SPRINT_PASS 2')
local park_file = assert(io.open(resource .. '/../../tests/fixtures/proc-parque-offers.json', 'rb'))
local park = assert(GSA.codec.decode(park_file:read('*a')))
park_file:close()
assert(park.scope == 'original_optional_park_photo_commission' and park.client_id == 'insurance_co')
assert(park.calm_by_default and park.area_id == 'central_park_calm' and park.product == 'images')
assert(park.offers[1].seed == 0 and park.review_offer_seed == 0)
assert(table.concat(park.offers[1].target_ids, ',') == 'park_bench_01,park_bench_02,park_bench_04')
assert(park.city_review[1].approved and not park.city_review[2].approved and park.city_review[2].area_fraction == 0.99)
assert(park.city_review[1].area_fraction == 0.85 and park.city_review[1].valid_fraction == 0.80)
for _, locale in ipairs({'en-US', 'pt-BR'}) do
    local pt = locale == 'pt-BR'
    command('parkphoto', locale, 6)
    contains(1, park.title[locale])
    contains(2, pt and 'seguradora' or 'insurer')
    contains(2, pt and 'Não é o desafio da Gimbalina' or 'It is not Gimbalina')
    contains(3, pt and 'interna e perimetral' or 'inner and perimeter')
    contains(4, '01, 02')
    contains(4, '99%')
    contains(5, '85%')
    contains(5, '80%')
    contains(6, pt and 'Não inicia um contrato' or 'Does not start a job')
end
chat = {}
handler(parked, 'gsageopedia', 'parkphoto', 'pt')
assert(#chat == 0)
handler(player, 'gsageopedia', 'parkphoto', 'pt', 'accept')
assert(#chat == 6 and chat[4]:find('parkphoto', 1, true) and chat[6]:find('/gsafactionidentity', 1, true))
local sepia_file = assert(io.open(assert(arg[6]), 'rb'))
local sepia = GSA.codec.decode(sepia_file:read('*a'))
sepia_file:close()
assert(sepia.suite == 'daguerreotype/0.1.0' and sepia.source_revision == news.original_revision and #sepia.cases == 9)
local cases = {}
for _, case in ipairs(sepia.cases) do
    assert(not cases[case.id] and case.rgba[4] == case.expected_rgba[4])
    cases[case.id] = case
end
local off = cases['both-off']
for i = 1, 4 do assert(off.rgba[i] == off.expected_rgba[i]) end
assert(cases['sepia-center'].expected_rgba[1] ~= off.expected_rgba[1])
assert(cases['dither-only-low-cell'].expected_rgba[1] ~= off.expected_rgba[1])
assert(cases['both-low-cell'].expected_rgba[1] ~= cases['both-high-cell'].expected_rgba[1])
for _, locale in ipairs({'en-US', 'pt-BR'}) do
    local pt = locale == 'pt-BR'
    command('sepia', locale, 5)
    contains(1, pt and 'Filtro Sépia Daguerreótipo' or 'Daguerreotype Sepia Filter')
    contains(2, pt and 'independente' or 'independent')
    contains(3, pt and 'fotos salvas' or 'saved photos')
    contains(3, pt and 'máscaras de privacidade' or 'privacy masks')
    contains(4, pt and 'Desligue os dois' or 'both switches off')
    contains(5, pt and 'Não muda a tela' or 'Does not change this client')
end
chat = {}
handler(parked, 'gsageopedia', 'sepia', 'pt')
assert(#chat == 0)
handler(player, 'gsageopedia', 'sepia', 'pt', 'apply')
assert(#chat == 6 and chat[4]:find('sepia', 1, true) and chat[6]:find('/gsafactionidentity', 1, true))
print('GSA_MTA_SHARED_DAGUERREOTYPE_REFERENCE_PASS 2')
print('GSA_MTA_SHARED_PARK_PHOTO_REFERENCE_PASS 2')
print('GSA_MTA_GEOPEDIA_HISTORICAL_MARKS_PASS 2')
print('GSA_MTA_ORLA_TROPICA_TRANSCRIPTS_PASS 3')
print('GSA_MTA_GEOPEDIA_ORIGINAL_TIME_SYNC_PASS 2')
print('GSA_MTA_CAMPAIGN_MENTOR_VOICES_PASS 3')

print('GSA_MTA_GEODESY_FM_ORIGINAL_ARCHIVE_PASS 3')
print('GSA_MTA_MOUNT_REVISION_REFERENCE_PASS 4')
print('GSA_MTA_GEOPEDIA_DMI_ZUPT_PASS 2')
print('GSA_MTA_GEOPEDIA_TRAJECTORY_DRIFT_PASS 2')
print('GSA_MTA_GEOPEDIA_DISPATCH_PAYPHONE_PASS 2')
print('GSA_MTA_GEOPEDIA_LIDAR_OCCLUSION_PASS 2')
print('GSA_MTA_GEOPEDIA_CAMERA_BENCH_PASS 2')
print('GSA_MTA_GEOPEDIA_LIDAR_RETURNS_PASS 2')
print('GSA_MTA_GEOPEDIA_GNSS_BASE_PASS 2')
print('GSA_MTA_GEOPEDIA_LEVER_ARM_PASS 2')
print('GSA_MTA_GEOPEDIA_IMU_INS_PASS 2')
print('GSA_MTA_GEOPEDIA_BORESIGHT_PASS 2')

print('GSA_MTA_GEOPEDIA_RMSE_PASS 2')
print('GSA_MTA_GEOPEDIA_PRIVACY_PASS 2')
print('GSA_MTA_GEOPEDIA_EXPOSURE_PASS 2')
print('GSA_MTA_GEOPEDIA_HEIGHT_FRAME_PASS 2')
print('GSA_MTA_GEOPEDIA_OVERLAP_NOTE_PASS 2')
print('GSA_MTA_GEOPEDIA_COVERAGE_NOTE_PASS 2')
print('GSA_MTA_GEOPEDIA_CHECKS_NOTE_PASS 2')
print('GSA_MTA_GEOPEDIA_TERRITORY_METER_PASS 2')
print('GSA_MTA_GEOPEDIA_SKY_DGNSS_PASS 2')
print('GSA_MTA_ORIGINAL_RADIO_LOCALES_PASS 6')
print('GSA_MTA_ORIGINAL_PORT_FOREMAN_PASS 2')
print('GSA_MTA_ORIGINAL_TEST_TRACK_PASS 2')
print('GSA_MTA_ORIGINAL_WORKSHOP_VOICES_PASS 4')

print('GSA_MTA_ORIGINAL_FIELD_DISPATCH_PASS 4')

print('GSA_MTA_GEOPEDIA_LIDAR_PREVIEW_PASS 2')

print('GSA_MTA_ORIGINAL_NAVIGATION_OVERLAY_PASS 2')

print('GSA_MTA_ORIGINAL_NAVIGATION_INITIALIZATION_PASS 4 2')
