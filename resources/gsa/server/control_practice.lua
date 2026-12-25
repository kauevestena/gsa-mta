-- Optional one-axis teaching example, not a campaign control, check, or survey gate.
-- Exact hundredths of a metre from pinned hist-01-control-lesson/0.1.0.
local controls = {
    {reference = 50001000, reading = 50000920},
    {reference = 50023000, reading = 50022880}
}
-- Two withheld reference alternatives from the same pinned fixture.
-- They audit the exact same prediction; neither participates in fit().
local withheld = {50012000, 50011930}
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
        local reading, reference = 50011865, withheld[1]
        local prediction = reading + offset
        tell(player, ('Synthetic check: %.2f %+.2f = %.2f m East; reference %.2f m. Prediction minus reference = %+.2f m (west of reference). This checks the fit, not a correction.')
            :format(reading / 100, offset / 100, prediction / 100, reference / 100, (prediction - reference) / 100))
    elseif (count == 1 or count == 2) and step == 'compare' then
        local _, locale = ...
        if locale and locale ~= 'en' and locale ~= 'pt' then
            tell(player, 'Use /gsacontrolpractice compare [en|pt].')
            return
        end
        local offset = fitted[player]
        if not offset then
            tell(player, locale == 'pt' and 'Ajuste primeiro os dois controles com /gsacontrolpractice fit.' or
                'Fit the two controls first with /gsacontrolpractice fit.')
            return
        end
        local prediction = 50011865 + offset
        local west, east = withheld[1], withheld[2]
        if locale == 'pt' then
            tell(player, ('Mesma previsão: %.2f m Leste. Referência A %.2f m: resíduo %+.2f m; referência B %.2f m: resíduo %+.2f m.')
                :format(prediction/100, west/100, (prediction-west)/100, east/100, (prediction-east)/100))
            tell(player, ('As duas alternativas têm erro absoluto %.2f m, em sentidos opostos. Translação de controle inalterada: %+.2f m.')
                :format(math.abs(prediction-west)/100, offset/100))
        else
            tell(player, ('Same prediction: %.2f m East. Reference A %.2f m: residual %+.2f m; reference B %.2f m: residual %+.2f m.')
                :format(prediction/100, west/100, (prediction-west)/100, east/100, (prediction-east)/100))
            tell(player, ('Both alternatives have %.2f m absolute error, in opposite directions. Control translation unchanged: %+.2f m.')
                :format(math.abs(prediction-west)/100, offset/100))
        end
    else
        tell(player, 'Use /gsacontrolpractice [fit|reveal]. Compare alternatives: /gsacontrolpractice compare [en|pt].')
    end
end)

addEventHandler('onPlayerQuit', root, function() fitted[source] = nil end)
