-- Private Mestre Bastos practice, not a field contract or a cadastre editor.
local Boundary = GSA.serra_boundary_pair
local published = {0, 0, 0}

local function tell(player, message)
    outputChatBox('[GSA Serra Practice] ' .. message, player, 180, 230, 255)
end

addCommandHandler('gsaserrapractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode = ...
    if select('#', ...) == 0 then
        tell(player, 'Mestre Bastos | Serra practice: compare two station readings with the historical record; report discrepancies without moving the published mark.')
        tell(player, 'Both pairs average 2 m east of the record. Do they both confirm movement? Try /gsaserrapractice agree and /gsaserrapractice recheck.')
        tell(player, 'Check the stations in 3D before interpreting the horizontal shift. This drill does not affect the campaign.')
        return
    end
    if select('#', ...) ~= 1 or (mode ~= 'agree' and mode ~= 'recheck') then
        tell(player, 'Use /gsaserrapractice [agree|recheck].')
        return
    end

    local height = mode == 'agree' and 0.02 or 0.05
    local result = Boundary.review(published, {
        {station = 'A', tick = 1, point_enu_m = {2, 0, height}},
        {station = 'B', tick = 2, point_enu_m = {2, 0, -height}}
    })
    tell(player, string.format('A/B heights: %+.2f/%+.2f m | 3D station difference: %.2f m | horizontal offset: %.2f m.',
        height, -height, result.repeat_3d_m, result.horizontal_offset_m))
    if result.displaced then
        tell(player, 'Repeat check passed. The field pair confirms horizontal displacement in this exercise. The historical record is unchanged.')
    else
        tell(player, 'Reoccupy the stations: the 3D repeat check failed. A large horizontal offset is not enough to confirm movement.')
    end
end)
