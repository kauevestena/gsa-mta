local resource = assert(arg[1])
for _, module in ipairs({'codec', 'science', 'camera', 'platform', 'quality', 'facades',
    'story_images', 'story_survey', 'story_bundle', 'sidewalk'}) do
    dofile(resource .. '/core/' .. module .. '.lua')
end

local W, J = GSA.sidewalk, GSA.codec
local survey = W.new({20, 40, 2}, 0, 0)
local function shoot(index, pass, speed)
    return assert(W.capture(survey, {18 + index * W.spacing, 40 + (pass - 1) * 2, 2}, {speed or 0, 0, 0}))
end
local function evaluate()
    return W.evaluate(W.report(survey, W.build(survey)))
end

assert(W.inspect(survey).next_position[1] == 43 and W.inspect(survey).next_control[1] == 18)
assert(W.inspect(survey).width_rmse_m == nil and W.inspect(survey).curb_height_rmse_m == nil)
assert(shoot(1, 1, 20).reason == 'motion_blur')
for index = 1, 7 do
    assert(shoot(index, 1).pixel and shoot(index, 2).pixel)
end
survey.redacted_through = #survey.exposures
assert(evaluate().reason == 'missing_features')
assert(shoot(8, 1).pixel and shoot(8, 2).pixel)
survey.redacted_through = #survey.exposures
local raw = W.inspect(survey)
assert(raw.feature_count == 8 and raw.check_pairs == 8 and raw.valid_image_fraction == 16 / 17)
assert(math.abs(raw.relative_rmse_m - math.sqrt((0.48^2 + 0.10^2) / 2)) < 1e-10)
assert(math.abs(raw.width_rmse_m - 0.48) < 1e-10 and math.abs(raw.curb_height_rmse_m - 0.10) < 1e-10)
assert(evaluate().reason == 'relative_rmse')

assert(shoot(0, 1).pixel and shoot(0, 2).pixel)
assert(W.inspect(survey).control_count == 2 and evaluate().reason == 'privacy_not_redacted')
survey.redacted_through = #survey.exposures
survey = W.restore(J.decode(J.encode(survey)))
local bundle = W.build(survey)
local report = W.report(survey, J.decode(J.encode(bundle)))
assert(report.width_rmse_m < 1e-9 and report.curb_height_rmse_m < 1e-9)
assert(report.relative_rmse_m < 1e-9 and report.check_pairs == 8 and W.evaluate(report).status == 'approved')
assert(math.abs(bundle.inventory[1].width_m - 1.9) < 1e-9)
assert(math.abs(bundle.inventory[1].curb_height_m - 0.11) < 1e-9)
bundle.inventory[1].width_m = 0
assert(W.evaluate(W.report(survey, bundle)).reason == 'format_invalid')
report.check_pairs = 0
assert(W.evaluate(report).reason == 'relative_rmse')
report.check_pairs, report.relative_rmse_m = 8, 0.2001
assert(W.evaluate(report).reason == 'relative_rmse')
report.relative_rmse_m, report.valid_image_fraction = 0.20, 0.799
assert(W.evaluate(report).reason == 'image_quality')
report.valid_image_fraction = 0.80
assert(W.evaluate(report).status == 'approved')
print('PASS sidewalk survey: two passes, differential-bias failure, separate local controls, relative checks and bundle validation')
