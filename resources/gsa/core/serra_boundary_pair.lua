-- Original HIST-09 per-mark calculation on already-reduced ENU occupations.
GSA = GSA or {}
local Boundary = {}
GSA.serra_boundary_pair = Boundary

local function finite(value)
    return type(value) == 'number' and value == value and math.abs(value) < math.huge
end

local function point(value)
    return type(value) == 'table' and #value == 3
        and finite(value[1]) and finite(value[2]) and finite(value[3])
end

-- Original total-station convention: radians measured from east toward north,
-- elevation from the horizon; the instrument sits 1.45 m above station ground.
function Boundary.reduce_shot(site_id, stations, shot)
    if type(stations) ~= 'table' or type(shot) ~= 'table' then return nil end
    local index, tick, time = shot.station_index, shot.physics_tick, shot.timestamp_s
    local slope, azimuth, elevation = shot.slope_m, shot.azimuth_rad, shot.elevation_rad
    if shot.monument_id ~= site_id or (index ~= 0 and index ~= 1)
        or not finite(tick) or tick <= 0 or tick % 1 ~= 0
        or not finite(time) or time < 0
        or not finite(slope) or slope <= 0 or slope > 30
        or not finite(azimuth) or azimuth < -math.pi or azimuth > math.pi
        or not finite(elevation) or elevation < -math.pi/2 or elevation > math.pi/2 then return nil end
    local ground = stations[index + 1]
    if not point(ground) then return nil end
    local horizontal = slope * math.cos(elevation)
    return {ground[1] + horizontal * math.cos(azimuth),
        ground[2] + horizontal * math.sin(azimuth),
        ground[3] + 1.45 + slope * math.sin(elevation)}
end

local function reference_ground(east, north)
    local function clip(value) return math.max(0, math.min(1, value)) end
    return {east, north, 100 + 28 * (clip((east - 501000)/1000) + clip((north - 7401000)/1000))}
end

-- Original fictional geometry only; the port's mission layout is not inferred.
function Boundary.reference_layout()
    local sites = {}
    for i = 1, 6 do
        local east, north = 501260 + 85*i, 7401620 + 35*(i % 2)
        local prism = reference_ground(east, north)
        prism[3] = prism[3] + 0.70
        sites[i] = {id = string.format('serra_divisa_marco_%02d', i), published_prism_enu_m = prism,
            station_a_ground_enu_m = reference_ground(east - 4, north - 8),
            station_b_ground_enu_m = reference_ground(east + 4, north - 8)}
    end
    return sites, {reference_ground(501305, 7401608), reference_ground(501810, 7401608)}
end

function Boundary.review(published, occupations)
    assert(point(published), 'invalid published ENU reference')
    local latest = {}
    for _, observation in ipairs(occupations) do
        local station, tick = observation.station, observation.tick
        assert((station == 'A' or station == 'B') and finite(tick) and tick > 0 and tick % 1 == 0
            and point(observation.point_enu_m), 'invalid boundary occupation')
        if not latest[station] or tick > latest[station].tick then latest[station] = observation end
    end

    local a, b = latest.A, latest.B
    local result = {tick_a = a and a.tick, tick_b = b and b.tick, resolved = false, displaced = false}
    if not a or not b then return result end

    local mean, repeat_squared, horizontal_squared = {}, 0, 0
    for axis = 1, 3 do
        local av, bv = a.point_enu_m[axis], b.point_enu_m[axis]
        mean[axis] = (av + bv) * 0.5
        repeat_squared = repeat_squared + (av - bv)^2
        if axis < 3 then horizontal_squared = horizontal_squared + (mean[axis] - published[axis])^2 end
    end

    result.mean_enu_m = mean
    result.repeat_3d_m = math.sqrt(repeat_squared)
    result.horizontal_offset_m = math.sqrt(horizontal_squared)
    result.resolved = result.repeat_3d_m <= 0.08
    result.displaced = result.resolved and result.horizontal_offset_m >= 1.5
    return result
end

-- Adapt validated raw ENU shots to the original per-station newest-tick review.
-- Do not change the supplied field records or the published reference.
function Boundary.review_raw(site, shots)
    local occupations = {}
    local stations = {site.station_a_ground_enu_m, site.station_b_ground_enu_m}
    for _, raw in ipairs(shots) do
        local reduced = Boundary.reduce_shot(site.id, stations, raw)
        if reduced then
            occupations[#occupations + 1] = {
                station = raw.station_index == 0 and 'A' or 'B',
                tick = raw.physics_tick, point_enu_m = reduced
            }
        end
    end
    return Boundary.review(site.published_prism_enu_m, occupations)
end

-- The prepared Office replay starts with reduced observations. Live custody,
-- field state, approval, and settlement are outside this function.
function Boundary.prepared_office_review(fixture, example)
    local upload_first = 'city.office.upload_first'
    local recollect = 'city.boundary.recollect'
    local unconfirmed = 'city.boundary.unconfirmed'
    local receipt = {}
    for _, id in ipairs(example.receipted_batch_ids) do receipt[id] = true end
    local active_shots, by_site = 0, {}
    for _, batch in ipairs(example.protected_batches) do
        if batch.contract == example.active_contract and receipt[batch.batch_id] then
            for _, row in ipairs(fixture.shot_sets[batch.shot_set]) do
                local same_site = by_site[row.site_id] or {}
                same_site[#same_site + 1] = {
                    station = row.station, tick = row.physics_tick, point_enu_m = row.observed_enu_m
                }
                by_site[row.site_id] = same_site
                active_shots = active_shots + 1
            end
        end
    end
    if active_shots == 0 then return {id = example.id, reviewed = false, feedback_key = upload_first} end
    local passed_repeat, confirmed, paired, maximum = 0, 0, 0, nil
    local gaps = {}
    for _, site in ipairs(fixture.references) do
        local result = Boundary.review(site.published_prism_enu_m, by_site[site.id] or {})
        if result.repeat_3d_m ~= nil then
            paired = paired + 1
            maximum = math.max(maximum or 0, result.repeat_3d_m)
        end
        if result.resolved then passed_repeat = passed_repeat + 1 end
        if result.displaced then
            confirmed = confirmed + 1
        else
            gaps[#gaps + 1] = {site_id = site.id, reason_key = result.resolved and unconfirmed or recollect}
        end
    end
    local required = #fixture.references
    local repeat_status = paired < required and 'insufficient_data' or
        (passed_repeat == required and 'passed' or 'failed')
    local failures = {}
    if repeat_status ~= 'passed' then failures[#failures + 1] = recollect end
    if confirmed ~= required then failures[#failures + 1] = unconfirmed end
    return {id = example.id, reviewed = true, protected_shots_reviewed = active_shots,
        paired_marks = paired, resolved_marks = passed_repeat, displaced_marks = confirmed,
        maximum_repeat_m = maximum, repeat_status = repeat_status, quality_passed = #failures == 0,
        failure_keys = failures, recollect = gaps}
end
