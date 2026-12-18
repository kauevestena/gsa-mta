-- Replay original HIST-11 measured angles/ranges and saved mount. This
-- layer has no right to mark data protected or decide a payout.
GSA = GSA or {}
local F = {}
GSA.finale_sector_slice = F
local Polar, Range = GSA.tunnel_slice, GSA.finale_sector_range

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

local function camera_frame(frame, slice)
    assert(type(frame) == 'table' and slice.tick % 15 == 0
        and frame.sample_id == 'final_camera_' .. string.format('%.0f', slice.tick)
        and frame.timestamp_s == slice.time_s and frame.camera_slot_id == 'van_pavement_down'
        and frame.strip_index == 0 and finite(frame.chainage_m) and frame.chainage_m >= -3.1
        and frame.chainage_m <= 67.1 and finite(frame.transverse_offset_m)
        and math.abs(frame.transverse_offset_m) <= .85 + .05 and finite(frame.estimated_elevation_m)
        and finite(frame.rut_mm) and frame.rut_mm >= 0 and finite(frame.lens_obstruction)
        and frame.lens_obstruction >= 0 and frame.lens_obstruction <= 1
        and type(frame.occluded) == 'boolean', 'invalid synchronized finale camera frame')
    return frame
end

function F.reconstruct(slice, sector_id)
    assert(Polar.valid_calibrated_header(slice) and slice.profile_id == 'lidar-l6',
        'invalid calibrated finale slice')
    assert(Polar.valid_mount(slice.mount), 'invalid captured finale mount')
    assert(type(slice.finale_ranges) == 'table' and slice.finale_ranges.corridor == sector_id,
        'finale range sector does not match protected batch')
    local camera = slice.pavement_frame ~= nil and camera_frame(slice.pavement_frame, slice) or nil
    assert(Polar.valid_return_array(slice.returns, camera and 0 or 1, 1024), 'invalid finale return count')

    local pose = Range.solve(slice.finale_ranges, slice.time_s)
    local projected = Polar.project_returns(slice, pose)
    local samples = {}
    for i, row in ipairs(projected) do
        -- Preserve the actual return ordinal, tick, rain flag and measured
        -- intensity. The cloud identity contract consumes decimal IDs.
        samples[i] = {sample_id=string.format('%.0f', row.id),physical_timestamp_seconds=row.time_s,
            position_enu_m={row.east,row.north,row.up},return_number=row.number,
            synthetic_rain=row.rain,intensity=row.intensity}
    end
    return {rack_needs_calibration=false,samples=samples,pavement_frame=camera}
end

function F.review_already_protected(protected_batches, sector_id)
    local batches = {}
    for _, batch in ipairs(protected_batches) do
        if batch.sector == sector_id then
            local prepared = {sector=sector_id,slices={}}
            for _, slice in ipairs(batch.slices) do
                assert(type(slice.rack_calibrated) == 'boolean', 'missing finale rack status')
                -- A rejected rack still reached the Office. Discard its
                -- returns and camera when evaluating evidence quality.
                prepared.slices[#prepared.slices+1] = slice.rack_calibrated
                    and F.reconstruct(slice, sector_id) or {rack_needs_calibration=true,samples={}}
            end
            batches[#batches+1] = prepared
        end
    end
    return GSA.finale_sector_office_preparation.review_sector(batches, sector_id)
end
