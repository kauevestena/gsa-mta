local resource, offers_file = assert(arg[1]), assert(arg[2])
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'sidewalk'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end
local W, J = GSA.sidewalk, GSA.codec
local file = assert(io.open(offers_file, 'rb'))
local fixtures = J.decode(file:read('*a'))
file:close()

local function shoot(survey, segment, pass, velocity)
    return W.capture(survey, {18 + segment * W.spacing, 40 + (pass - 1) * 2, 2}, {velocity or 0, 0, 0})
end
local function review(survey, bundle)
    return W.evaluate(W.report(survey, bundle or W.build(survey)), survey.offer_id)
end
local function keys(survey)
    return W.report(survey, W.build(survey)).feature_ids
end
local function check_keys(actual, expected)
    assert(#actual == #expected)
    for i = 1, #expected do assert(actual[i] == expected[i]) end
end

for _, fixture in ipairs(fixtures.offers) do
    local offer = assert(W.optional_offer(fixture.id))
    for _, field in ipairs({'variant', 'minimum_platform_level', 'base_coords', 'base_xp', 'university_reputation'}) do
        assert(offer[field] == fixture[field], field)
    end
    check_keys(offer.target_ids, fixture.target_ids)
    offer.target_ids[1] = 'overwritten'
    check_keys(W.optional_offer(fixture.id).target_ids, fixture.target_ids)

    local survey = W.new({20, 40, 2}, 0, 0, fixture.id)
    local wanted = {}
    for i, id in ipairs(fixture.target_ids) do wanted[i] = tonumber(id:match('%d+$')) end
    assert(W.inspect(survey).next_segment == wanted[1])
    local unassigned = fixture.minimum_platform_level == 1 and 5 or 1
    local frame, reason = shoot(survey, unassigned, 1)
    assert(frame == nil and reason == 'unassigned_segment' and #survey.exposures == 0)
    local measurement, _, direction = W.measurement(survey, unassigned)
    assert(measurement == nil and direction == nil)

    for i = 1, #wanted - 1 do
        assert(shoot(survey, wanted[i], 1).pixel and shoot(survey, wanted[i], 2).pixel)
    end
    survey.redacted_through = #survey.exposures
    assert(review(survey).reason == 'missing_features')
    assert(shoot(survey, wanted[#wanted], 1).pixel and shoot(survey, wanted[#wanted], 2).pixel)
    survey.redacted_through = #survey.exposures
    assert(review(survey).reason == 'relative_rmse')
    assert(shoot(survey, 0, 1).pixel and shoot(survey, 0, 2).pixel)
    assert(review(survey).reason == 'privacy_not_redacted')
    survey.redacted_through = #survey.exposures
    assert(review(survey).status == 'approved')
    check_keys(keys(survey), fixture.target_ids)
    local raw = J.encode(survey)
    assert(not pcall(W.restore, J.decode(raw))) -- Never restore optional work as HIST-03.
    local other = fixture.id == fixtures.offers[1].id and fixtures.offers[2].id or fixtures.offers[1].id
    assert(not pcall(W.restore, J.decode(raw), other))
    survey = W.restore(J.decode(raw), fixture.id)
    assert(review(survey).status == 'approved')
    check_keys(keys(survey), fixture.target_ids)

    local wrong_id = W.build(survey)
    wrong_id.contract_id = W.contract_id
    assert(review(survey, wrong_id).reason == 'format_invalid')
    local approved_report = W.report(survey, W.build(survey))
    assert(W.evaluate(approved_report).reason == 'format_invalid')
    assert(W.evaluate(approved_report, other).reason == 'format_invalid')
    local wrong_target = W.report(survey, W.build(survey))
    wrong_target.feature_ids[#wrong_target.feature_ids] = 'sidewalk_seg_99'
    assert(W.evaluate(wrong_target, fixture.id).reason == 'missing_features')
    local foreign_evidence = J.decode(raw)
    foreign_evidence.exposures[1].position[1] = unassigned * W.spacing - 2
    assert(not pcall(W.restore, foreign_evidence, fixture.id))
end
local id = 'proc_calcadas_sidewalks_loop_b_3'
local function submitted(frac, rmse)
    return {offer_id=id, format_valid=true, privacy_redacted=true, feature_count=3,
        feature_ids={'sidewalk_seg_05','sidewalk_seg_07','sidewalk_seg_08'},
        check_pairs=1, valid_image_fraction=frac, relative_rmse_m=rmse}
end
for _, case in ipairs({{0.80,0.20,236,72},{0.98,0.20,265,81},
    {0.80,0.05,265,81},{0.98,0.05,295,90},{1,0,295,90}}) do
    local quote=assert(W.optional_quote(submitted(case[1],case[2]), id))
    assert(quote.coords==case[3] and quote.xp==case[4] and quote.university_reputation==1)
end
assert(not W.optional_quote(submitted(0.799,0.05), id))
assert(not W.optional_quote(submitted(0.98,0.201), id))
assert(not W.optional_quote(submitted(1,0), 'proc_calcadas_sidewalks_loop_b_7'))
assert(not W.optional_quote(submitted(1,0)))
local missing=submitted(1,0)
missing.privacy_redacted=false
assert(not W.optional_quote(missing,id))
missing.privacy_redacted,missing.format_valid=true,false
assert(not W.optional_quote(missing,id))
assert(not W.optional_offer('arbitrary-offer'))
print('GSA_MTA_UNIVERSITY_QUALITY_QUOTE_PASS on-time margins, scope, and compliance')
print('GSA_MTA_OPTIONAL_SIDEWALK_SCOPE_PASS ' .. #fixtures.offers)
