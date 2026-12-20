-- A comparison of prepared evidence, not a live mission or settlement path.
local F = GSA.finale_sector_review
local G = GSA.finale_sector_geometry
local Field = GSA.finale_sector_field
local PointView = GSA.finale_point_view
local CloudGrid = GSA.finale_sector_cloud_grid
local CloudPlanes = GSA.finale_sector_cloud_planes
local Pavement = GSA.finale_sector_pavement_replay
local old, port, waterfront, serra =
    'final_sector_old_center', 'final_sector_port', 'final_sector_waterfront', 'final_sector_serra'

local function tell(player, message)
    outputChatBox('[GSA Finale Practice] ' .. message, player, 180, 230, 255)
end

local function metres(value)
    if type(value) ~= 'string' or not value:match('^%-?%d%d?%.?%d?%d?%d?$') then return nil end
    if not value:find('.', 1, true) and #value:gsub('^-', '') > 2 then return nil end
    local n = tonumber(value)
    if n and math.abs(n) <= 99 then return n end
end

local function practice_pad(player, horizontal, vertical)
    local h, v = metres(horizontal), metres(vertical)
    if not h or not v or h < 0 then
        tell(player, 'Use /gsafinalepractice pad <horizontal_m> <vertical_m>. Horizontal is nonnegative; use up to three decimals.')
        return
    end
    -- Start at the original Old Center pad. East stands in for any
    -- horizontal bearing; offsets are not player or deployed map positions.
    local pad = G.anchors(old).upload
    local candidate = {pad[1]+h, pad[2], pad[3]+v}
    local inside = G.upload_at(candidate) == old
    tell(player, string.format('Old Center pad | offset %.3f m horizontal, %+.3f m vertical | %.8f m in 3D: %s the 5 m radius.',
        h, v, math.sqrt(h*h+v*v), inside and 'within' or 'outside'))
    tell(player, 'This checks position only. No evidence is recorded, uploaded or credited.')
end

local function practice_batch(player, same)
    local pad = same and old or port
    local state = {contract='HIST-11', area='sao_datum_final_corridors', product='pavement_profile',
        mode='van', state='collecting', speed_m_s=0.5, now_s=100, expires_s=100,
        first_slice_corridor=old, pending_lidar_returns=12}
    local at = G.anchors(pad).upload
    local eligible = Field.offload_sector(state, at)
    tell(player, 'Prepared batch: 12 Old Center returns. The van is at the ' ..
        (same and 'Old Center' or 'Port') .. ' pad at 0.50 m/s.')
    if eligible == old then
        tell(player, 'Matching pad: the batch qualifies to request offload. This exercise protects nothing and leaves the returns pending.')
    else
        tell(player, 'Wrong pad: Port cannot relabel an Old Center batch. Keep the returns pending and go back to Old Center.')
    end
end

local function practice_handoff(player, pending)
    local may_review,reason=Field.delivery_entry(pending and 12 or 0)
    tell(player, 'Arnaldo | Prepared case: all four sectors already have protected uploads.')
    if reason=='upload_first' then
        tell(player, '12 new Old Center returns are still in the van. Upload at the matching pad first; the Office has not run review or settlement.')
    elseif may_review then
        tell(player, 'No returns remain in the van. The Office can now review the four protected uploads; point cloud and pavement still have to pass.')
    end
    tell(player, 'This drill does not record, upload, approve, or pay anything.')
end

local function practice_thin_grid(player)
    -- Exact prepared 'coverage_pass_mean_fail' from the shared
    -- ordinary finale grid witness. The north row really is clipped.
    local grid = CloudGrid.grid({120, -87.25, 184, -84.75}, 2)
    local bins = {}
    for i=1,32 do
        bins[i] = i <= 6 and 0 or 80
        bins[32+i] = 20
    end
    bins[32] = 559
    local result = CloudGrid.summarize_bins(grid, bins, true, 20, .90)
    tell(player, string.format('%d returns over %.0f m² | mean %.5f returns/m²: %s | useful cells meeting target: %d/%d: %s.',
        result.point_count, result.area_m2, result.mean_density, result.density_pass and 'pass' or 'fail',
        result.covered_cells, result.total_cells, result.coverage_pass and 'pass' or 'fail'))
    tell(player, 'Enough cells pass, but the cloud is one return short of the mean-density minimum. The two checks are independent; this is only practice.')
end

local function practice_planes(player, sample)
    -- Two Old Center witnesses from the shared hist-11-sector-cloud-planes
    -- suite. Prepared offsets are not capture, trajectory control, or coverage.
    local refs = G.cloud_check_patches(old)
    local west, east = refs[1].center_enu_m, refs[2].center_enu_m
    local points
    if sample == 'gap' then
        points = {{west[1], west[2], west[3]+.05}, {west[1], west[2], west[3]-.05},
            {east[1]+1.000001, east[2], east[3]}}
    else
        points = {{west[1], west[2], west[3]+.05000562468362934}, {east[1], east[2], east[3]-.05003}}
    end
    local result = CloudPlanes.review(old, points)
    tell(player, 'Old Center | two independent road checks; the RMSE limit is 0.05000 m per patch.')
    for i, patch in ipairs(result.patches) do
        local chainage = refs[i].chainage_m
        if patch.sample_count == 0 then
            tell(player, string.format('%d m patch: no samples inside the check box. Recollect this patch; there is no RMSE.', chainage))
        else
            tell(player, string.format('%d m patch: %d sample(s), RMSE %.5f m: %s.', chainage, patch.sample_count,
                patch.rmse_m, patch.passed and 'pass' or 'above limit; recollect this patch'))
        end
    end
    tell(player, 'A passing patch cannot cover a failed one. This checks prepared samples only; no offload, Office approval, or credit.')
end

local function practice_strip(player, wide_only)
    -- Two prepared Old Center records from hist-11-sector-pavement-replay.
    -- The fourth gap moves returns sideways, not out of the corridor.
    local anchor = G.anchors(old)
    local e, n = anchor.start[1], anchor.start[2]
    local base = G.surface_up(old, e, n)
    local lidar, camera = {}, {}
    for section=0,63 do
        local offsets = wide_only and section == 55 and {-1, -.3, .3, 1} or {-1, -.08, .08, 1}
        for x, east in ipairs({.2, .4, .6, .8}) do
            for y, north in ipairs(offsets) do
                local drift = section == 5 and .005 * (-1)^(x+y) or 0
                lidar[#lidar+1] = {position_enu_m={e+section+east,n+north,
                    base+anchor.crossfall_fraction*north+drift},synthetic_rain=false}
            end
        end
        if section ~= 40 then
            camera[#camera+1] = {chainage_m=section+.25, strip_index=0,
                lens_obstruction=section == 7 and .3 or 0, occluded=section == 18,
                rut_mm=section == 5 and 2.1236 or 0}
        end
    end
    -- Simulated protected slices, never the player's actual vehicle or office data.
    local slices = {{rack_needs_calibration=false,samples=lidar}}
    for _, frame in ipairs(camera) do
        slices[#slices+1] = {rack_needs_calibration=false,samples={},pavement_frame=frame}
    end
    local report = Pavement.review_protected(old, {{sector=old,slices=slices}})
    local result = report.pavement
    tell(player, string.format('Old Center pavement: %d wide-corridor returns; %d/64 sections covered (%.2f%%). Pavement %s; at least 95%% is required.',
        report.retained_returns, result.covered, result.coverage*100, result.passes and 'passes' or 'fails'))
    local section = old .. '_strip_0_st_055'
    if report.support_gaps[section] then
        tell(player, '55–56 m: the camera is usable and 16 returns remain in the wider corridor, but none cover the narrow strip. Recollect this section, too.')
    else
        tell(player, '55–56 m: the narrow strip has support. The gaps at 7, 18, and 40 m still need recollection even when pavement passes.')
    end
    tell(player, 'Prepared pavement evidence only; no cloud approval, upload, or campaign credit.')
end

local function practice_grid(player, even)
    -- Same 800 distinct prepared returns over the same 40 m². Only
    -- their assignment to ten useful 2 m cells changes.
    local grid = CloudGrid.grid({0, 0, 10, 4}, 2)
    local bins = {}
    if even then
        for i=1,10 do bins[i] = 80 end
    else
        bins[1], bins[2] = 400, 400
    end
    local result = CloudGrid.summarize_bins(grid, bins, true, 20, .90)
    tell(player, string.format('%d returns over %.0f m² | mean %.1f returns/m²: %s | useful cells meeting target: %d/%d (%d%%): %s.',
        result.point_count, result.area_m2, result.mean_density, result.density_pass and 'pass' or 'fail',
        result.covered_cells, result.total_cells, math.floor(result.coverage * 100 + .5), result.coverage_pass and 'pass' or 'fail'))
    if result.coverage_pass then
        tell(player, 'Spreading the same returns brings all ten cells up to target. This is cloud-grid practice only, not Office approval.')
    else
        tell(player, 'The mean passes but eight cells are empty. Recollect those cells; extra returns in the two covered cells cannot fill them.')
    end
end

local function practice_deadline(player, example)
    local offsets = {due=86400, late=88200, edge=108000, expired=108001}
    if not offsets[example] then
        tell(player, 'Use /gsafinalepractice deadline due, late, edge or expired.')
        return
    end
    -- Prepare a fixed acceptance instant; never read the server clock,
    -- an account, capture buffer, Office result, or career ledger.
    local window, factor = Field.calendar_window(72000, 72000 + offsets[example])
    local example_time = {due='24 h exactly', late='24 h 30 min', edge='30 h exactly', expired='30 h and 1 s'}
    if window == 'expired' then
        tell(player, example_time[example] .. ' since acceptance: expired; this Office attempt is outside the calendar window.')
    elseif window == 'late' then
        tell(player, string.format('%s since acceptance: still in the window; %.1f%% late reduction in Coords, not XP.',
            example_time[example], factor * 100))
    else
        tell(player, example_time[example] .. ' since acceptance: on time, no late reduction in Coords.')
    end
    tell(player, 'Calendar example only. Quality still must pass. This does not start a timer, accept a delivery or pay.')
end

local function practice_point_view(player, mode)
    if mode=='refresh' then
        local anchor={0,0,100}
        local short=PointView.needs_refresh(true,anchor,{29.999,0,100})
        local exact=PointView.needs_refresh(true,anchor,{0,24,118})
        tell(player, 'From the last view: 29.999 m ' .. (short and 'refreshes' or 'keeps the sample')
            .. '; 24 m horizontal and 18 m up ' .. (exact and 'refreshes' or 'keeps the sample') .. ' at exactly 30 m in 3D.')
    else
        local demo={locked={true,false,false,true},scene={true,true,false,true},ordinary={false,true,true,true}}
        local input=demo[mode]
        if not input then
            tell(player, 'Use /gsafinalepractice view locked, scene, ordinary or refresh.')
            return
        end
        local shown=PointView.visibility(input[1],input[2],input[3],input[4])
        local function status(v) return v and 'visible' or 'hidden' end
        tell(player, 'Ordinary city: ' ..status(shown[1]) .. ' | Scene point view: ' ..status(shown[2])
            .. ' | Survey overlay: ' ..status(shown[3]) .. '.')
    end
    tell(player, 'Prepared display example only. The scene points are not measured LiDAR. No unlock, data change, or payout.')
end

local function practice_summary(player)
    local function row(name,status,value)
        return {name=name,status=status,value=value}
    end
    -- Hand-authored projection of the original shared roll-up witness,
    -- not an Office receipt, live sector result or campaign verdict.
    local function prepared(id,coverage,density,plane,pavement,slope,roughness,roughness_status,coverage_status,plane_status)
        return {id=id,cloud_metrics={row('lidar_coverage',coverage_status,coverage),
            row('lidar_density_points_per_m2','passed',density),row('plane_to_plane_rmse_m',plane_status,plane)},
            pavement_metrics={row('pavement_coverage','passed',pavement),row('pavement_cross_slope_rmse','passed',slope),
            row('pavement_iri_rmse_m_per_km',roughness_status,roughness)},reasons={},areas={}}
    end
    local examples={
        prepared(old,.91,21,.040,.99,.0040,.20,'passed','passed','passed'),
        prepared(port,.89,23,.065,.96,.0048,.19,'passed','failed','failed'),
        prepared(waterfront,.93,21,.071,.95,.0044,nil,'insufficient_data','passed','failed'),
        prepared(serra,.87,25,.033,.97,.0048,.81,'failed','failed','passed'),
    }
    local result=F.summarize(examples)
    local m={}
    for _,item in ipairs(result.metrics) do m[item.name]=item end
    local name={[old]='Old Center',[port]='Port',[waterfront]='Waterfront',[serra]='Serra'}
    tell(player,'Arnaldo | The Office keeps one limiting row per metric, not a citywide average.')
    local cover,density,plane=m.lidar_coverage,m.lidar_density_points_per_m2,m.plane_to_plane_rmse_m
    tell(player,string.format('Cloud: %.0f%% coverage (%s, failed); %.0f returns/m² (%s, earliest tie); %.3f m plane RMSE (%s, failed).',
        cover.value*100,name[cover.sector_id],density.value,name[density.sector_id],plane.value,name[plane.sector_id]))
    local pavement,slope,roughness=m.pavement_coverage,m.pavement_cross_slope_rmse,m.pavement_iri_rmse_m_per_km
    tell(player,string.format('Pavement: %.0f%% coverage (%s); %.2f%% cross-slope RMSE (%s). IRI RMSE: insufficient data (%s), not zero.',
        pavement.value*100,name[pavement.sector_id],slope.value*100,name[slope.sector_id],name[roughness.sector_id]))
    tell(player,'The missing IRI row takes precedence over the numeric failure. Every sector still needs its own upload and both checks. No Office submission or payout.')
end

addCommandHandler('gsafinalepractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode, horizontal, vertical = ...
    if mode == 'summary' then
        if select('#', ...) == 1 then practice_summary(player)
        else tell(player, 'Use /gsafinalepractice summary.') end
        return
    end
    if mode == 'view' then
        practice_point_view(player, select('#', ...) == 2 and horizontal or nil)
        return
    end
    if mode == 'deadline' then
        practice_deadline(player, select('#', ...) == 2 and horizontal or nil)
        return
    end
    if select('#', ...) == 0 then
        tell(player, 'Arnaldo | Great Survey practice: four batches arrived from the contracted roads. Do they cover all four sectors? This drill does not affect the campaign.')
        tell(player, 'Try before, after, cloud or profile for Office practice; grid-even and grid-clustered compare coverage; grid-thin shows the reverse failure. Use strip wide-only for pavement support.')
        tell(player, 'Try handoff pending or handoff cleared for Office entry; planes gap, planes limit, pad 3 4, same-sector and other-sector are separate drills. Try deadline due or view locked.')
        return
    end
    if mode=='handoff' then
        if select('#', ...) == 2 and (horizontal=='pending' or horizontal=='cleared') then
            practice_handoff(player,horizontal=='pending')
        else
            tell(player, 'Use /gsafinalepractice handoff pending or /gsafinalepractice handoff cleared.')
        end
        return
    end
    if select('#', ...) == 1 and mode == 'grid-thin' then
        practice_thin_grid(player)
        return
    end
    if select('#', ...) == 1 and (mode == 'grid-even' or mode == 'grid-clustered') then
        practice_grid(player, mode == 'grid-even')
        return
    end
    if mode == 'strip' then
        if select('#', ...) == 2 and (horizontal == 'covered' or horizontal == 'wide-only') then
            practice_strip(player, horizontal == 'wide-only')
        else
            tell(player, 'Use /gsafinalepractice strip covered or /gsafinalepractice strip wide-only.')
        end
        return
    end
    if mode == 'planes' then
        if select('#', ...) == 2 and (horizontal == 'gap' or horizontal == 'limit') then
            practice_planes(player, horizontal)
        else
            tell(player, 'Use /gsafinalepractice planes gap or /gsafinalepractice planes limit.')
        end
        return
    end
    if mode == 'pad' then
        if select('#', ...) ~= 3 then horizontal, vertical = nil, nil end
        practice_pad(player, horizontal, vertical)
        return
    end
    if select('#', ...) == 1 and (mode == 'same-sector' or mode == 'other-sector') then
        practice_batch(player, mode == 'same-sector')
        return
    end
    if select('#', ...) ~= 1 or (mode ~= 'before' and mode ~= 'after' and mode ~= 'cloud' and mode ~= 'profile') then
        tell(player, 'Use /gsafinalepractice [before|after|cloud|profile], pad <horizontal_m> <vertical_m>, same-sector, other-sector, grid-even, grid-clustered or grid-thin.')
        return
    end
    local batches = {}
    local sectors = {old, port, waterfront, mode == 'before' and old or serra}
    for _, id in ipairs(sectors) do
        batches[#batches+1] = {sector_id=id, lidar_slice_count=1}
    end
    local quality = {}
    for _, id in ipairs({old, port, waterfront, serra}) do
        quality[#quality+1] = {id=id, cloud_pass=not (mode == 'cloud' and id == waterfront),
            pavement_pass=not (mode == 'profile' and id == serra)}
    end
    local report = F.review(batches, quality)
    tell(player, string.format('Protected batches: %d | sectors uploaded: %d/4 | sectors passing both reviews: %d/4.',
        #batches, #report.uploaded_ids, #report.passed_ids))
    if report.passed then
        tell(player, 'All four pass in this exercise. No payout or campaign completion.')
        return
    end
    for _, sector in ipairs(report.sectors) do
        if sector.reason == 'missing_upload' then
            tell(player, sector.title .. ': no protected upload. Recollect and upload from this sector; a second batch from another sector cannot replace it.')
        elseif sector.reason == 'cloud_review' then
            tell(player, sector.title .. ': pavement profile passed, point cloud did not. Review the cloud result independently.')
        elseif sector.reason == 'pavement_review' then
            tell(player, sector.title .. ': point cloud passed, pavement profile did not. Review the pavement result independently.')
        end
    end
end)
