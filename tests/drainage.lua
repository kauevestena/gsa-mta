local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'drainage'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end

local D, J = GSA.drainage, GSA.codec
local function shoot(survey, index, side, speed)
    return assert(D.capture(survey, {(index - 1) * 15 + side * 2, 0, 0}, {speed or 0, 0, 0}))
end

for _, variant in ipairs({'ordinary', 'calm'}) do
    local survey = D.new({0, 0, 0}, 0, 0, variant)
    assert(D.inspect(survey).next_position[1] == -2)
    assert(shoot(survey, 1, -1).pixel and D.inspect(survey).next_position[1] == 2)
    assert(shoot(survey, 1, 1).pixel)

    local third = shoot(survey, 2, -1, 5)
    local preview = D.inspect(survey)
    assert(preview.raining == (variant == 'ordinary'))
    if variant == 'ordinary' then
        assert(third.reason == 'rain_blur' and preview.valid_image_fraction < 0.80)
        survey.exposure = 'short'
        assert(shoot(survey, 2, -1, 5).pixel)
    else
        assert(third.pixel)
    end
    assert(shoot(survey, 2, 1).pixel)
    survey.redacted_through = #survey.exposures
    assert(D.evaluate(D.report(survey, D.build(survey))).reason == 'missing_features')
    -- Leave the final drain unobserved. Eleven is the minimum accepted inventory.
    for index = 3, 11 do
        assert(shoot(survey, index, -1).pixel)
        assert(shoot(survey, index, 1).pixel)
    end

    survey = D.restore(J.decode(J.encode(survey)), variant)
    assert(D.evaluate(D.report(survey, D.build(survey))).reason == 'privacy_not_redacted')
    survey.redacted_through = #survey.exposures
    local bundle = D.build(survey)
    local report = D.report(survey, J.decode(J.encode(bundle)))
    assert(report.feature_count == 11 and report.checkpoint_count == 3)
    assert(math.abs(report.absolute_rmse_m - 0.44) < 1e-8 and D.evaluate(report).status == 'approved')
    assert(math.abs(bundle.inventory[1].position_m[1] - 0.36) < 1e-8)
    report.absolute_rmse_m = 2.001
    assert(D.evaluate(report).reason == 'absolute_rmse')
    report.absolute_rmse_m, report.valid_image_fraction = 2, 0.799
    assert(D.evaluate(report).reason == 'image_quality')
    report.valid_image_fraction = 0.80
    assert(D.evaluate(report).status == 'approved')
    bundle.inventory[1].position_m[1] = 0
    assert(D.evaluate(D.report(survey, bundle)).reason == 'format_invalid')
end

print('PASS drainage inventory: announced rain, mitigation, calm equivalence, withheld checks, privacy and format')
