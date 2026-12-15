-- Optional one-axis teaching example, not a campaign control, check, or survey gate.
-- Exact hundredths of a metre from pinned hist-01-control-lesson/0.1.0.
local controls = {
    {reference = 50001000, reading = 50000920},
    {reference = 50023000, reading = 50022880}
}
local fitted = setmetatable({}, {__mode = 'k'})

local function tell(player, message)
    outputChatBox('[GSA Control Practice] ' .. message, player, 180, 230, 255)
end

local function fit()
    local first = controls[1].reference - controls[1].reading
    local second = controls[2].reference - controls[2].reading
    return (first + second) / #controls, first, second
end

addCommandHandler('gsacontrolpractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end

    local count, step = select('#', ...), ...
    if count == 0 then
        tell(player, 'Optional synthetic exercise, no campaign credit. Use /gsacontrolpractice fit, then /gsacontrolpractice reveal.' ..
            ' Inspector Bia: Keep the checkpoint out of your fit so it can test the result.')
        tell(player, ('East in metres (public reference / simulated reading): Control 01 %.2f / %.2f; Control 02 %.2f / %.2f.')
            :format(controls[1].reference / 100, controls[1].reading / 100,
                controls[2].reference / 100, controls[2].reading / 100))
    elseif count == 1 and step == 'fit' then
        local offset, first, second = fit()
        fitted[player] = offset
        tell(player, ('Control differences (reference minus reading): %+.2f m and %+.2f m. Mean %+.2f m; add it eastward. Now use /gsacontrolpractice reveal.')
            :format(first / 100, second / 100, offset / 100))
    elseif count == 1 and step == 'reveal' then
        local offset = fitted[player]
        if not offset then
            tell(player, 'Fit the two controls first with /gsacontrolpractice fit.')
            return
        end
        local reading, reference = 50011865, 50012000
        local prediction = reading + offset
        tell(player, ('Synthetic check: %.2f %+.2f = %.2f m East; reference %.2f m. Prediction minus reference = %+.2f m (west of reference). This checks the fit, not a correction.')
            :format(reading / 100, offset / 100, prediction / 100, reference / 100, (prediction - reference) / 100))
    else
        tell(player, 'Use /gsacontrolpractice [fit|reveal].')
    end
end)

addEventHandler('onPlayerQuit', root, function() fitted[source] = nil end)
