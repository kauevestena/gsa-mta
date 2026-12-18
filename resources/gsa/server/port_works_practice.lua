-- Prepared comparisons only. No live survey, account access or settlement.
local W = GSA.port_works_review
local T = GSA.port_works_transfer

local worksite = 'port_clandestine_perimeter'
local mocks = {
    gap = {rows={89, 91, 90, 90}, field=true, calibrated=true, points=8000},
    even = {rows={90, 90, 90, 90}, field=true, calibrated=true, points=8000},
    office = {rows={100, 100, 100, 100}, points=10000},
    uncalibrated = {rows={100, 100, 100, 100}, field=true, calibrated=false, points=10000},
    field = {rows={100, 100, 100, 100}, field=true, calibrated=true, points=10000}
}

local function tell(player, message)
    outputChatBox('[GSA Worksite Practice] ' .. message, player, 180, 230, 255)
end

local function field_transfer_drill(player, moved)
    local active, status = T.advance(nil, {op='begin', pad=0, pending=12, speed_mps=0.5,
        mms_mode=true, contract_state='collecting'})
    assert(status=='started')
    local function tick(previous, speed, now)
        return T.advance(previous, {op='tick', pad=0, pending=12, speed_mps=speed,
            mms_mode=true, dt_s=2, now_s=now, expires_s=104, active_snapshot=true})
    end
    active,status = tick(active,0.5,102)
    assert(status=='running')
    tell(player, 'Field pad practice: 2 of 4 seconds elapsed at 0.50 m/s, the allowed limit.')
    local pad
    active,status,pad = tick(active,moved and 0.51 or 0.5,104)
    if status=='request_commit' and pad==0 then
        tell(player, 'Four seconds at the same pad requests a commit. It does not protect the batch or pass Office review by itself.')
    elseif status=='interrupted' then
        tell(player, 'At 0.51 m/s the transfer is interrupted. The returns are still pending; a new attempt needs all four seconds.')
    end
end

addCommandHandler('gsaworkspractice', function(player, _, ...)
    if not isElement(player) or getElementType(player) ~= 'player' then return end
    local mode = ...
    if select('#', ...) == 0 then
        tell(player, 'Ghost Construction practice: would you accept a perimeter with 360 of its 400 cells covered? This drill does not affect the campaign.')
        tell(player, 'Compare /gsaworkspractice gap and even, then office, uncalibrated and field. Use transfer and moved to try the countdown.')
        return
    end
    if select('#', ...) == 1 and (mode == 'transfer' or mode == 'moved') then
        field_transfer_drill(player, mode == 'moved')
        return
    end
    local example = type(mode) == 'string' and mocks[mode]
    if select('#', ...) ~= 1 or not example then
        tell(player, 'Use /gsaworkspractice [gap|even|office|uncalibrated|field|transfer|moved].')
        return
    end

    local rows = example.rows
    -- The classroom cloud is fixed. Ask the original field-upload filter
    -- which of these prepared, already-protected batches would qualify.
    local batches = {{id='practice-office', slices={{rack_calibrated=true, ranges_corridor=worksite}}}}
    if example.field then
        batches[2] = {id='practice-field', field_pad=0,
            slices={{rack_calibrated=example.calibrated, ranges_corridor=worksite}}}
    end
    local uploads = assert(W.field_upload_count(batches))
    local totals = {100, 100, 100, 100}
    local report = W.review({covered=rows, total=totals, base_cloud_passed=true,
        qualifying_field_uploads=uploads, protected_batches=#batches, eligible_points=example.points})
    local total = rows[1] + rows[2] + rows[3] + rows[4]
    tell(player, string.format('Covered: %d/400 | south %d/100, east %d/100, north %d/100, west %d/100 | qualifying field uploads: %d.',
        total, rows[1], rows[2], rows[3], rows[4], uploads))
    if report.delivery_passed then
        tell(player, 'Pass in this exercise. Each side reaches at least 90%, and the protected field upload is present. No campaign credit.')
    elseif not report.cloud_passed then
        tell(player, 'Recollect the ' .. table.concat(report.short_sides, ', ') .. ' side: each side must reach 90%. The overall total does not fill a gap.')
    elseif not report.field_upload_passed then
        if example.field then
            tell(player, 'The cloud passes and the field batch is protected, but its rack was not calibrated. It does not count as a field upload.')
        else
            tell(player, 'The cloud passes, but an Office-only batch cannot replace a calibrated, protected field upload.')
        end
    end
end)
