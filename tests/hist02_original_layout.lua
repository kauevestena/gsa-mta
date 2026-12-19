-- A scene-layout witness, not independent field control or a client map placement.
local resource, fixture_path = assert(arg[1]), assert(arg[2])
for _, module in ipairs({'codec','science','camera','platform','quality','facades',
    'story_images','story_survey','story_bundle','drainage'}) do
    dofile(resource..'/core/'..module..'.lua')
end
local D, J = GSA.drainage, GSA.codec
local file = assert(io.open(fixture_path, 'rb'))
local fixture = J.decode(file:read('*a'))
file:close()
assert(fixture.units == 'm' and #fixture.targets == D.target_count)

-- The teaching row sits 5 m north of the MTA desk. Its world location is not
-- set by the canonical fixture, so check it at two unrelated desk anchors.
local function near(a, b)
    return math.abs(a-b) < 1e-8
end
local function replay(anchor)
    local survey = D.new(anchor, 0, 0, 'ordinary', nil, D.captured_weather_model)
    local function capture(target, side)
        local local_xyz = target.position_local_enu_m
        local position = {anchor[1] + local_xyz[1] + side * 2, anchor[2], anchor[3]}
        local frame = assert(D.capture(survey, position, {0, 0, 0}, false))
        assert(frame.feature_id == target.id and frame.side == (side < 0 and 'west' or 'east'))
        assert(frame.pixel and frame.ray, target.id)
    end
    local function protect()
        survey.redacted_through = #survey.exposures
        local bundle = J.decode(J.encode(D.build(survey)))
        return bundle, D.report(survey, bundle)
    end
    for index, target in ipairs(fixture.targets) do
        capture(target, -1)
        if index < #fixture.targets - 1 then capture(target, 1) end
    end
    capture(fixture.targets[#fixture.targets - 1], -1)
    local _, partial = protect()
    assert(partial.feature_count == 10 and partial.usable_images == #survey.exposures)
    assert(D.evaluate(partial).reason == 'missing_features')
    capture(fixture.targets[#fixture.targets - 1], 1)
    local _, threshold = protect()
    assert(threshold.feature_count == 11 and D.evaluate(threshold).status == 'approved')
    capture(fixture.targets[#fixture.targets], 1)

    local bundle, complete = protect()
    assert(complete.feature_count == 12 and complete.checkpoint_count == 4)
    assert(complete.valid_image_fraction == 1 and D.evaluate(complete).status == 'approved')
    assert(near(complete.absolute_rmse_m, 0.44))
    for index, entry in ipairs(bundle.inventory) do
        local target = fixture.targets[index]
        local truth = target.position_local_enu_m
        local estimate = entry.position_m
        assert(entry.feature_id == target.id)
        -- The known independent synthetic navigation bias must survive.
        -- The layout is used for comparison here, never as the estimate.
        assert(near(estimate[1] - truth[1], 0.36))
        assert(near(estimate[2] - (truth[2] + 5), -0.24))
        assert(near(estimate[3] - truth[3], 0.08))
    end
end
replay({100, 200, 12})
replay({-1700, 802, 30})
print('GSA_MTA_HIST02_ORIGINAL_LAYOUT_REPLAY_PASS 12')
