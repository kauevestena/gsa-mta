-- Private Mestre Bastos practice, not a field contract or a cadastre editor.
local Boundary = GSA.serra_boundary_pair
local published = {0, 0, 0}

local function tell(player, message)
    outputChatBox('[GSA Serra Practice] ' .. message, player, 180, 230, 255)
end

addCommandHandler('gsaserrapractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode, mark = ...
    local count = select('#', ...)
    if mode == 'layout' and count <= 2 then
        local index = tonumber(mark or '1')
        if not index or index % 1 ~= 0 or index < 1 or index > 6 then
            tell(player, 'Use /gsaserrapractice layout with a mark number from 1 to 6.')
            return
        end
        local sites, pads = Boundary.reference_layout()
        local site = sites[index]
        local prism, first, second = site.published_prism_enu_m, site.station_a_ground_enu_m, site.station_b_ground_enu_m
        tell(player, string.format('Original mark %02d | Historical prism ENU (%.0f, %.0f, %.3f) m. Nothing is measured or edited here.',
            index, prism[1], prism[2], prism[3]))
        tell(player, string.format('A ground (%.0f, %.0f, %.3f) m; B ground (%.0f, %.0f, %.3f) m. Instrument elevations: %.3f / %.3f m.',
            first[1], first[2], first[3], second[1], second[2], second[3], first[3] + 1.45, second[3] + 1.45))
        tell(player, string.format('Two upload pads at E %.0f and %.0f, both at N %.0f. Pads are not observing stations. This is the original fictional layout, not a playable route.',
            pads[1][1], pads[2][1], pads[1][2]))
        return
    end
    if select('#', ...) == 0 then
        tell(player, 'Mestre Bastos | Serra practice: compare two station readings with the historical record; report discrepancies without moving the published mark.')
        tell(player, 'Both pairs average 2 m east of the record. Do they both confirm movement? Try /gsaserrapractice agree or recheck; use shot to reduce one raw reading.')
        tell(player, 'Check the stations in 3D before interpreting the horizontal shift. This drill does not affect the campaign.')
        return
    end
    if select('#', ...) == 1 and mode == 'shot' then
        local result = Boundary.reduce_shot('demo', {{100, 200, 50}, {108, 200, 51}}, {
            monument_id = 'demo', station_index = 0, physics_tick = 1, timestamp_s = 0,
            slope_m = 6, azimuth_rad = 0, elevation_rad = 0})
        tell(player, 'Station A: (100, 200, 50) m ENU. A horizontal 6 m shot at azimuth zero points east, not north. The instrument is 1.45 m above station ground.')
        tell(player, string.format('Reduced ENU: (%.2f, %.2f, %.2f) m. This is one reading, not a station pair or proof of movement.', result[1], result[2], result[3]))
        return
    end
    if select('#', ...) ~= 1 or (mode ~= 'agree' and mode ~= 'recheck') then
        tell(player, 'Use /gsaserrapractice [agree|recheck|shot|layout <1–6>].')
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
