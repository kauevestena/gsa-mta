-- Prepared comparisons only. No live survey, account access or settlement.
local W = GSA.port_works_review
local T = GSA.port_works_transfer

local mocks = {
    gap = {{89, 91, 90, 90}, 1, 8000},
    even = {{90, 90, 90, 90}, 1, 8000},
    office = {{100, 100, 100, 100}, 0, 10000},
    field = {{100, 100, 100, 100}, 1, 10000}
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
        tell(player, 'Compare /gsaworkspractice gap and even, then office, field, transfer and moved. Coverage and protected transfer are separate checks.')
        return
    end
    if select('#', ...) == 1 and (mode == 'transfer' or mode == 'moved') then
        field_transfer_drill(player, mode == 'moved')
        return
    end
    local example = type(mode) == 'string' and mocks[mode]
    if select('#', ...) ~= 1 or not example then
        tell(player, 'Use /gsaworkspractice [gap|even|office|field|transfer|moved].')
        return
    end

    local rows, uploads, points = example[1], example[2], example[3]
    local totals = {100, 100, 100, 100}
    local report = W.review({covered=rows, total=totals, base_cloud_passed=true,
        qualifying_field_uploads=uploads, protected_batches=1, eligible_points=points})
    local total = rows[1] + rows[2] + rows[3] + rows[4]
    tell(player, string.format('Covered: %d/400 | south %d/100, east %d/100, north %d/100, west %d/100 | protected field uploads: %d.',
        total, rows[1], rows[2], rows[3], rows[4], uploads))
    if report.delivery_passed then
        tell(player, 'Pass in this exercise. Each side reaches at least 90%, and the protected field upload is present. No campaign credit.')
    elseif not report.cloud_passed then
        tell(player, 'Recollect the ' .. table.concat(report.short_sides, ', ') .. ' side: each side must reach 90%. The overall total does not fill a gap.')
    elseif not report.field_upload_passed then
        tell(player, 'The cloud passes, but an Office-only batch cannot replace a calibrated, protected field upload.')
    end
end)
