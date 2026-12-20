-- Private Mestre Bastos practice, not a field contract or a cadastre editor.
local Boundary = GSA.serra_boundary_pair
local published = {0, 0, 0}

local function tell(player, message)
    outputChatBox('[GSA Serra Practice] ' .. message, player, 180, 230, 255)
end

-- Synthetic raw readings from the original mark-01 A/B reference coordinates.
local function office_sample(player, example)
    local offsets = {confirm = 2, reobserve = 2, below = 1.4, single = 2}
    local east_offset = offsets[example]
    if not east_offset then
        tell(player, 'Use /gsaserrapractice office [confirm|reobserve|below|single].')
        return
    end
    local sites = Boundary.reference_layout()
    local site = sites[1]
    local prism = site.published_prism_enu_m
    local dz = example == 'reobserve' and 0.05 or 0.02
    local shots = {}
    local station_ground = {site.station_a_ground_enu_m, site.station_b_ground_enu_m}
    local atan2 = math.atan2 or math.atan
    for i = 1, (example == 'single' and 1 or 2) do
        local ground, sign = station_ground[i], i == 1 and 1 or -1
        local east, north = prism[1] + east_offset - ground[1], prism[2] - ground[2]
        local up = prism[3] + sign * dz - (ground[3] + 1.45)
        local horizontal = math.sqrt(east*east + north*north)
        shots[i] = {monument_id = site.id, station_index = i - 1, physics_tick = i,
            timestamp_s = i/60, slope_m = math.sqrt(horizontal*horizontal + up*up),
            azimuth_rad = atan2(north, east), elevation_rad = atan2(up, horizontal)}
    end
    local report = Boundary.review_raw(site, shots)
    tell(player, 'Original mark 01 | Synthetic raw readings use 1.45 m instrument height. Published prism stays (501345, 7401655, 128.700) m ENU.')
    if not report.mean_enu_m then
        tell(player, 'No pair result: station B is missing. A alone cannot confirm movement.')
        return
    end
    tell(player, string.format('3D repeat %.2f m | horizontal offset %.2f m.',
        report.repeat_3d_m, report.horizontal_offset_m))
    if report.displaced then
        tell(player, 'Horizontal displacement confirmed in this exercise; the historical coordinate stays unchanged.')
    elseif report.resolved then
        tell(player, 'Repeat check passed, but the offset is below the 1.50 m detection limit.')
    else
        tell(player, 'Reoccupy the stations. The 3D repeat failed, so the same horizontal offset does not confirm movement.')
    end
end

addCommandHandler('gsaserrapractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode, mark = ...
    local count = select('#', ...)
    if mode == 'office' and count <= 2 then
        office_sample(player, mark or 'confirm')
        return
    end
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
        tell(player, 'Check the stations in 3D before interpreting the horizontal shift. Try /gsaserrapractice office for raw readings through Office review. This drill does not affect the campaign.')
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
        tell(player, 'Use /gsaserrapractice [agree|recheck|shot|layout <1–6>|office].')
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
