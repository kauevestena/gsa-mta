-- Private, stateless Inspector Bia exercise; no campaign or Office receipts.
local R = GSA.rain_recipe
local density_lesson
-- A–G from the pinned synthetic corridor. North and Up are zero throughout.
local protected = {
    {id='A', position_enu_m={0.05,0,0}, intensity=0.699999988079071},
    {id='B', position_enu_m={-0.15,0,0}, intensity=0.15000000596046448},
    {id='C', position_enu_m={-0.35,0,0}, intensity=0.15000000596046448},
    {id='D', position_enu_m={1,0,0}, intensity=0.699999988079071},
    {id='E', position_enu_m={1.2,0,0}, intensity=0.699999988079071},
    {id='F', position_enu_m={1.4,0,0}, intensity=0.23999999463558197},
    {id='G', position_enu_m={2.4,0,0}, intensity=0.699999988079071}
}
local clip = {min_enu_m={0,-1,-1}, max_enu_m={3,1,1}}
local function tell(player, message)
    outputChatBox('[GSA Rain Practice] ' .. message, player, 180, 230, 255)
end

local function pending_lesson(player, site)
    local P=GSA.rain_pending_trace
    local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
        rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',
        enu_m=site.centerline[1],rack_needs_calibration=true}
    local vehicle={pending_returns=999,pending_slices=9,protected_returns=0,free_units=0,
        remaining_autonomy_s=10,gimbalina_fled=false}
    local function prepare(tick, ranges)
        local observations={}
        for _,range in ipairs(ranges) do
            observations[#observations+1]={azimuth_rad=0.1,elevation_rad=0,range_m=range,
                intensity=0.5,number=1,total=1,rain=false}
        end
        return P.prepare(field,{tick=tick,ranges=GSA.rain_range_replay.reference_packet(),returns=observations},vehicle)
    end
    tell(player,'Prepared pickup: 999 pending returns and no new storage units available.')
    local next_slice=prepare(40,{6.001,6.0})
    if not next_slice then return end
    tell(player,string.format('6.001 m is discarded; 6.000 m counts. Now %d pending; %d extra storage units used.',
        next_slice.pending_returns,next_slice.units_taken))
    vehicle.pending_returns,vehicle.pending_slices=next_slice.pending_returns,next_slice.pending_slices
    local none,empty=prepare(41,{6.001})
    local failed,full=prepare(42,{5.99})
    if not none and empty=='empty' and not failed and full=='capacity' then
        tell(player,string.format('An all-cut slice uses no space. A 5.99 m return would start a new unit, so it is rejected; %d stay pending.',
            vehicle.pending_returns))
    end
    if next_slice.pending.rack_needs_calibration then
        tell(player,'Pending scans are not Office evidence. Even after offload, the flagged rack slice cannot count. Practice only; nothing is stored.')
    end
end

-- Fixed projections of the five prepared shared fixture reports. CI checks
-- every number against the real evaluator; a chat command need not re-run
-- thousands of distance comparisons on the MTA simulation thread.
local cumulative_lesson = {
    'No protected upload: no Office report. Pending returns do not count.',
    'West uploaded: 3006 raw, 1 removed by the recipe, 3005 in pavement, 150/300 cells. Geometry fails.',
    'Middle still pending: the west report is unchanged (3006 raw, 150/300 cells).',
    'All uploaded, filter off: 6016 raw, 0 removed by the recipe, 6015 in pavement, 300/300 cells. Geometry passes but the report is not eligible.',
    'Same uploads, filter on: 6016 raw, 1 removed by the recipe, 6015 in pavement, 300/300 cells. The report is eligible; this example does not submit or pay.',
}

-- Read-only projection of the shared seven-step recovery rehearsal.
local function recovery_lesson(player)
    tell(player, 'Three protected uploads, rain at night. With the recipe OFF the geometry passes, but the Office refuses delivery. No credit.')
    tell(player, 'Enable the recipe before saving. After reload it is still ON, but the old report is not restored. Review the same uploads again.')
    tell(player, 'The fresh filtered review accepts the prepared delivery once. After another reload the story is complete.')
    tell(player, 'Starting it again is refused. Repeating delivery finds no active contract and earns no second credit.')
    tell(player, 'This practice changes nothing: no save, upload, payout, or story progress.')
end

local function layout(player, part)
    if part ~= nil and part ~= 'pads' and part ~= 'checks' and part ~= 'office' and part ~= 'stations' and part ~= 'ranges' and part ~= 'replay' and part ~= 'density' and part ~= 'accuracy' and part ~= 'field' and part ~= 'closeout' and part ~= 'offload' and part ~= 'pending' and part ~= 'cumulative' and part ~= 'recovery' then
        tell(player, 'Use /gsarainpractice layout [pads|checks|office|stations|ranges|replay|density|accuracy|field|closeout|offload|pending|cumulative|recovery].')
        return
    end
    local site = GSA.rain_reference_layout.read()
    local west, east = site.centerline[1], site.centerline[2]
    if part == 'pads' then
        for i, p in ipairs(site.pads) do
            tell(player, string.format('Original upload pad %d | E %d / N %d / U %d m.', i, p[1], p[2], p[3]))
        end
    elseif part == 'checks' then
        for i, panel in ipairs(site.panels) do
            local p = panel.point
            tell(player, string.format('Original check panel %d top | E %d / N %d / U %.2f m | %.0f cm above road.',
                i, p[1], p[2], p[3], panel.rise*100))
        end
    elseif part == 'stations' then
        local layout = GSA.rain_reference_layout
        local last = layout.station_last(site)
        local first_point = layout.station_origin(site, 0)
        local last_point = layout.station_origin(site, last)
        tell(player, string.format('Original range origins %d–%d: every %d m from E %d to %d, all at N %.1f / U %d m.',
            0, last, site.station_spacing, first_point[1], last_point[1], first_point[2], first_point[3]))
        local first_tie = first_point[1]+site.station_spacing/2
        local second_tie = first_tie+site.station_spacing
        tell(player, string.format('At a midpoint choose the even station: E %d uses %d, E %d uses %d.',
            first_tie, layout.station_at_east(site, first_tie), second_tie, layout.station_at_east(site, second_tie)))
        tell(player, 'The approaches do not add stations. These are original range origins, not MTA navigation or upload pads.')
    elseif part == 'ranges' then
        local replay=GSA.rain_range_replay
        local raw, time=replay.reference_packet()
        local pose=replay.solve(raw,time)
        local p=pose.position_enu_m
        tell(player,string.format('Station %d, eight recorded ranges. Recovered E %.3f / N %.3f / U %.3f m; heading %.2f deg from east.',
            raw.station,p[1],p[2],p[3],math.deg(pose.heading_rad)))
        tell(player,'This synthetic replay used no capture pose. The position envelope is not the driving lane or Office crop.')
    elseif part == 'replay' then
        local demo=GSA.rain_polar_replay
        local slice=demo.reference_slice()
        local strategies={{'off','unfiltered'},{'on','filtered'}}
        tell(player,'One calibrated synthetic slice: seven recorded polar returns, reprojected from eight ranges and the recorded tilted mount.')
        for _,strategy in ipairs(strategies) do
            local result=demo.replay(slice,strategy[2])
            local labels={}
            for _,id in ipairs(result.review.derived_ids) do
                labels[#labels+1]=string.char(65 + id - slice.tick*1024)
            end
            tell(player,string.format('Recipe %s, then original Office crop: road points %s.',
                strategy[1],table.concat(labels,', ')))
        end
        tell(player,'Dim returns B and C support A before cropping. Bright G has no support. No live scan or Office upload.')
    elseif part == 'density' then
        -- Public synthetic examples do not depend on player state. Keep
        -- just the fixed display lines, not the prepared point clouds.
        if not density_lesson then
            local D=GSA.rain_office_density
            density_lesson={}
            for i,witness in ipairs({{270,20},{269,23}}) do
                local result=D.review(D.prepared_example(witness[1],witness[2]))
                density_lesson[i]=string.format('%d/%d squares: coverage %s. %.3f points/m²: mean density %s.',
                    result.covered,result.useful_cells,result.coverage_pass and 'passes' or 'fails',
                    result.mean_density,result.mean_density_pass and 'passes' or 'fails')
            end
        end
        for _,line in ipairs(density_lesson) do tell(player,line) end
        tell(player,'The mean includes all 1,200 m², even the empty squares. This compares two prepared results, not a delivery.')
    elseif part == 'accuracy' then
        local P=GSA.rain_office_panels
        local common={0.25,0.25,0.25,0.25,0.25}
        local high={0.07,0.07,0.07,0.07,0.07}
        local low={-0.07,-0.07,-0.07,-0.07,-0.07}
        local zero={0,0,0,0,0}
        local uniform=P.review(P.prepared_example({common,common,common}))
        local alternate=P.review(P.prepared_example({high,low,high}))
        local sparse=P.review(P.prepared_example({zero,zero,{0,0,0}}))
        tell(player,string.format('Common +25 cm: absolute RMSE %.2f m (%s); relative RMSE %.2f m (%s).',
            uniform.worst_plane_rmse_m,uniform.absolute_status,uniform.relative_rmse_m,uniform.relative_status))
        tell(player,string.format('Alternating +7, -7, +7 cm: absolute %.2f m (%s); relative %.2f m (%s).',
            alternate.worst_plane_rmse_m,alternate.absolute_status,alternate.relative_rmse_m,alternate.relative_status))
        if sparse.relative_status=='insufficient_data' then
            tell(player,'Three hits on panel 3 can support its plane, but five are needed to estimate its mean for the relative check.')
        end
        tell(player,'Compare limits of 0.20 m absolute and 0.10 m relative. These prepared samples cannot approve a delivery.')
    elseif part == 'field' then
        local Field=GSA.rain_field_reference
        local open,profile,slice=Field.opening(),Field.profile(),Field.slice(17)
        tell(player,string.format('Original job opens at %02d:00 in rain. Due after %.1f hours, expires after %.1f hours.',
            open.hour,open.due_after_s/3600,open.expires_after_s/3600))
        tell(player,'Recording requires LiDAR on, an owned working pickup or van, rain at night, and the original lane. Calm City still needs rain.')
        tell(player,string.format('Both use L5: %d scans/s, %d m return cutoff. At tick %d the original schedules %d pulses, not guaranteed returns.',
            profile.scan_rate_hz,profile.max_measured_range_m,slice.tick,slice.pulse_slots))
        tell(player,'A rack needing calibration can record a flagged slice; it cannot enter Office review. Original field reference only.')
    elseif part == 'closeout' then
        local C=GSA.rain_office_closeout
        -- One prepared geometry-passing summary, not an actual upload.
        local row={protected_batches=1,eligible_raw_returns=6500,retained_after_recipe=6500,
            inside_pavement=6500,cloud_pass=true,filter_selected=false}
        local off=C.review(row)
        if off.next=='city.rain_survey.apply_filter' then
            tell(player,'Cloud geometry passes but the recipe is off: reprocess the same protected upload with the rain filter on.')
        end
        row.filter_selected=true
        row.retained_after_recipe=6290
        row.inside_pavement=6240
        local on=C.review(row)
        if on.passed then
            tell(player,string.format('Filter on and geometry still passes: %d removed by the recipe, %d more outside the pavement.',
                on.removed_by_recipe,row.retained_after_recipe-row.inside_pavement))
            tell(player,'The original quality report is now eligible for settlement. This prepared example does not submit anything or pay Coords.')
        end
    elseif part == 'offload' then
        local R=GSA.rain_offload_reference
        local pad=site.pads[2]
        local on=R.near({pad[1],pad[2],pad[3]+8},{})
        local over=R.near({pad[1],pad[2],pad[3]+8.01},{})
        if on and not over then
            tell(player,'Original field pad radius: 8 m in 3D. At the same map position, 8.00 m above qualifies; 8.01 m above does not.')
        end
        tell(player,'Recognized generic city unloads use 10 m horizontally. The driving lane alone is not an unload point.')
        local result,remaining=R.preview({active_contract=true,state_after_clock='rework',pending_returns=64,
            position_enu_m=pad,generic_markers={},custody_outcome='failed'})
        if result=='upload_failed' then
            tell(player,string.format('A failed operation keeps all %d pending returns. This example neither transfers nor delivers anything.',remaining))
        end
    elseif part == 'pending' then
        pending_lesson(player,site)
    elseif part == 'cumulative' then
        for _,line in ipairs(cumulative_lesson) do tell(player,line) end
    elseif part == 'recovery' then
        recovery_lesson(player)
    elseif part == 'office' then
        local lo, hi, road, tolerance = GSA.rain_reference_layout.office_bounds(site)
        tell(player, string.format('Original Office crop after recipe choice: E %d to %d; N %d to %d m (inclusive).',
            lo[1], hi[1], lo[2], hi[2]))
        tell(player, string.format('Return height must be within %.2f m of the %.2f m road. The %d m approaches are in the lane but not in review.',
            tolerance, road, site.extension))
        local included = {}
        for i, pad in ipairs(site.pads) do
            if GSA.rain_reference_layout.office_contains(site, pad) then included[#included+1] = tostring(i) end
        end
        tell(player, 'Inside this crop at pad height: pads '..table.concat(included, ' and ')..'. Original reference only; no upload was reviewed.')
    else
        tell(player, string.format('Original fictional ENU: E %d–%d at N %d; %d m nominal avenue.',
            west[1], east[1], west[2], east[1]-west[1]))
        tell(player, string.format('The lane is %d m long by %d m wide including both approaches: %d < U < %d m. Road width: %.1f m.',
            east[1]-west[1]+2*site.extension, 2*site.half_width, site.open_up[1], site.open_up[2], site.road_width))
        tell(player, 'Use /gsarainpractice layout with pads, checks, office, stations, ranges, replay, density, accuracy, field, closeout, offload, pending, cumulative or recovery. Reference only; these are not MTA map positions.')
    end
end

local function practice_deadline(player, example)
    local office_s,window,fraction,elapsed=GSA.rain_calendar_window.example(example)
    if not office_s then
        tell(player, 'Use /gsarainpractice deadline midnight, due, late, edge or expired.')
        return
    end
    local hour=math.floor(office_s/3600)%24
    local minute=math.floor(office_s/60)%60
    local time=string.format('Next day %02d:%02d',hour,minute)
    if office_s%60~=0 then time=time..string.format(':%02d',office_s%60) end
    if window=='expired' then
        tell(player,time..' | Outside the delivery window: strictly after 04:30.')
    elseif window=='late' then
        tell(player,string.format('%s | Still in the window: %.1f%% late reduction in Coords, not XP.',time,fraction*100))
    elseif elapsed==10800 then
        tell(player,time..' | 3 h since acceptance at 21:00. Midnight does not restart the clock.')
    else
        tell(player,time..' | On time at the 03:00 target. No late reduction in Coords.')
    end
    tell(player,'The Office attempt, not capture or upload, sets this time. Quality still must pass. Practice only; nothing is accepted or paid.')
end

local function practice_weather(player, example)
    local weather=GSA.rain_weather_reference
    if example=='start' then
        local now,_,intensity=weather.start(75600)
        local tomorrow=weather.start(75601)
        tell(player,string.format('Start at 21:00 exactly and wait %d s. Start one second later and wait %d h 59 min 59 s to the next 21:00. Rain starts at intensity %.1f.',
            now-75600,math.floor((tomorrow-75601)/3600),intensity))
    elseif example=='edge' or example=='expired' then
        local at=example=='edge' and 102600 or 102601
        local locked,raining=weather.manual('HIST-08',true,at,102600,true,.8)
        if locked then
            tell(player,'04:30 exactly: still active. The manual switch is locked and cannot turn off the rain.')
        elseif not raining then
            tell(player,'04:30:01: expired. The manual switch can turn off rain, but that cannot reopen delivery.')
        end
    else
        tell(player,'Use /gsarainpractice weather start, edge or expired.')
        return
    end
    tell(player,'Prepared calendar and weather only. No live clock, weather, observations or save are changed.')
end

addCommandHandler('gsarainpractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode, part = ...
    if mode == 'weather' then
        if select('#', ...) ~= 2 then part = nil end
        practice_weather(player, part)
        return
    end
    if mode == 'deadline' then
        if select('#', ...) ~= 2 then part = nil end
        practice_deadline(player, part)
        return
    end
    if mode == 'layout' and select('#', ...) <= 2 then
        layout(player, part)
        return
    end
    if select('#', ...) == 0 then
        tell(player, 'Inspector Bia | Night of Rain practice: keep the raw upload, compare recipe off and on, then crop to the road.')
        tell(player, 'Road East 0 to 3 m. Keep intensity >= 0.24 with at least two other raw points within 0.45 m, even dim or outside the road.')
        local cues = {}
        for _, point in ipairs(protected) do
            cues[#cues+1] = string.format('%s %.2f/%.2f', point.id, point.position_enu_m[1], point.intensity)
        end
        tell(player, 'Raw East/intensity (North and Up zero): ' .. table.concat(cues, ' | '))
        tell(player, 'Predict whether A and G survive, then try /gsarainpractice off and /gsarainpractice on. No campaign progress.')
        return
    end
    if select('#', ...) ~= 1 or (mode ~= 'off' and mode ~= 'on') then
        tell(player, 'Use /gsarainpractice [off|on]. For the reference, use /gsarainpractice layout.')
        return
    end
    local result, clipped = R.review(protected, mode == 'on' and 'filtered' or 'unfiltered', clip)
    tell(player, string.format('Recipe %s | raw: %d | removed by recipe: %d | outside road after recipe: %d.',
        mode, result.input_count, result.removed_by_recipe, clipped))
    tell(player, 'Road point IDs: ' .. table.concat(result.derived_ids, ', ') .. '.')
end)
