local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'signs'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end

local A, J = GSA.signs, GSA.codec
local survey = A.new({10, 20, 3}, 0, 0)
local function shot(index, offset)
    return assert(A.capture(survey, {10 + index * A.spacing + offset, 20, 3}, {0, 0, 0}))
end
local function report()
    return A.report(survey, A.build(survey))
end

assert(A.inspect(survey).next_station.feature_id == 'sign_01')
assert(shot(1, -1.5).reason == 'glare')
for index = 1, 11 do
    assert(shot(index, -3).pixel and shot(index, 3).pixel)
end
assert(shot(12, -3).pixel)
survey.redacted_through = #survey.exposures
assert(A.evaluate(report()).reason == 'missing_features')
assert(shot(12, 3).pixel)
survey.redacted_through = #survey.exposures
local before = report()
assert(before.feature_count == 12 and before.check_pairs == 11 and before.relative_rmse_m > 0.35)
assert(before.valid_image_fraction == 24 / 25 and A.evaluate(before).reason == 'relative_rmse')

for _, index in ipairs({0, 13}) do
    assert(shot(index, -3).pixel and shot(index, 3).pixel)
end
assert(A.evaluate(report()).reason == 'privacy_not_redacted')
survey.redacted_through = #survey.exposures
survey = A.restore(J.decode(J.encode(survey)))
local bundle = A.build(survey)
local corrected = A.report(survey, J.decode(J.encode(bundle)))
assert(corrected.control_count == 2 and corrected.check_pairs == 11 and corrected.relative_rmse_m < 1e-9)
assert(A.evaluate(corrected).status == 'approved')
corrected.check_pairs = 0
assert(A.evaluate(corrected).reason == 'relative_rmse')
corrected.check_pairs, corrected.relative_rmse_m = 11, 0.1501
assert(A.evaluate(corrected).reason == 'relative_rmse')
corrected.relative_rmse_m, corrected.valid_image_fraction = 0.15, 0.849
assert(A.evaluate(corrected).reason == 'image_quality')
corrected.valid_image_fraction = 0.85
assert(A.evaluate(corrected).status == 'approved')
bundle.inventory[1].feature_id = 'sign_02'
assert(A.evaluate(A.report(survey, bundle)).reason == 'format_invalid')
print('PASS Avenue Traffic Signs: two views, glare recovery, independent spacing QC and bundle validation')

-- Field status and delivery share scientific decisions, not authorization.
local field = {feature_count = GSA.signs.target_count, valid_image_fraction = 0.85}
assert(GSA.signs.field_failure(field) == 'relative_rmse')
field.check_pairs, field.relative_rmse_m = 0, 0.15
assert(GSA.signs.field_failure(field) == 'relative_rmse')
field.check_pairs, field.relative_rmse_m = 1, 0.15001
assert(GSA.signs.field_failure(field) == 'relative_rmse')
field.relative_rmse_m = 0.15
assert(GSA.signs.field_failure(field) == nil and GSA.signs.evaluate(field).reason == 'format_invalid')
field.format_valid = true
assert(GSA.signs.evaluate(field).reason == 'privacy_not_redacted')
field.privacy_redacted = true
assert(GSA.signs.evaluate(field).status == 'approved')
