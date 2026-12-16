-- Informational clock witness only; no Bus Corridor permissions or capture system.
local function valid_integer_in(value, low, high)
    return type(value) == 'number' and value >= low and value <= high and value % 1 == 0
end

addCommandHandler('gsasurveywindow', function(player)
    if not isElement(player) or getElementType(player) ~= 'player' then return end

    local hour, minute
    if type(getTime) == 'function' then hour, minute = getTime() end
    local result = 'Current MTA game time is unavailable.'
    if valid_integer_in(hour, 0, 23) and valid_integer_in(minute, 0, 59) then
        -- Original BusSurveyCorridor.IsSurveyWindow: start included, end excluded.
        local within = GSA.bus_lane.is_open(hour * 3600 + minute * 60)
        result = ('MTA game time %02d:%02d is %s the window.'):format(hour, minute, within and 'inside' or 'outside')
    end
    outputChatBox('[GSA Survey Window] Original Bus Corridor capture window: 10:00 to before 16:00. '
        .. result .. ' Informational only; the Bus Corridor mission is not playable here.', player, 180, 230, 255)
end)
