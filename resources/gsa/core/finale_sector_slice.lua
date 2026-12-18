-- Replay original HIST-11 measured angles/ranges and saved mount. This
-- layer has no right to mark data protected or decide a payout.
GSA = GSA or {}
local F = {}
GSA.finale_sector_slice = F
local Polar, Range = GSA.tunnel_slice, GSA.finale_sector_range

local function finite(x)
    return type(x) == 'number' and x == x and math.abs(x) < math.huge
end

function F.validate_camera(frame, slice)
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

-- These validators are shared by live capture and bounded Office decode.
function F.validate_raw_header(slice)
    assert(type(slice) == 'table' and finite(slice.tick) and slice.tick >= 1
        and slice.tick < 2^43 and slice.tick % 1 == 0 and slice.time_s == slice.tick/60
        and slice.profile_id == 'lidar-l6' and type(slice.rack_calibrated) == 'boolean'
        and Polar.valid_mount(slice.mount), 'invalid raw finale slice')
    local ranges = slice.finale_ranges
    Range.solve(ranges, slice.time_s)
    local camera = slice.pavement_frame ~= nil and F.validate_camera(slice.pavement_frame, slice) or nil
    return ranges,camera
end

function F.valid_raw_return(row)
    return Polar.valid_measurement(row) and row.range_m <= 5
        and finite(row.azimuth_rad) and finite(row.elevation_rad)
end

-- Keep a bounded pending packet independent of the writer's scratch data.
-- An uncalibrated packet is still vehicle data; only the Office rejects it.
function F.copy_raw(slice)
    local ranges,camera=F.validate_raw_header(slice)
    assert(Polar.valid_return_array(slice.returns, camera and 0 or 1, 1024), 'invalid finale return count')
    local rows = {}
    for i,r in ipairs(slice.returns) do
        assert(F.valid_raw_return(r), 'invalid pending finale range')
        rows[i] = {azimuth_rad=r.azimuth_rad,elevation_rad=r.elevation_rad,range_m=r.range_m,
            intensity=r.intensity,number=r.number,total=r.total,rain=r.rain}
    end
    local function antenna(a)
        return {origin=a.origin,east=a.east,north=a.north,up=a.up}
    end
    local l,q = slice.mount.lever_arm_body_m,slice.mount.sensor_to_body_xyzw
    local frame = camera and {sample_id=camera.sample_id,timestamp_s=camera.timestamp_s,
        camera_slot_id=camera.camera_slot_id,strip_index=camera.strip_index,
        chainage_m=camera.chainage_m,transverse_offset_m=camera.transverse_offset_m,
        estimated_elevation_m=camera.estimated_elevation_m,rut_mm=camera.rut_mm,
        lens_obstruction=camera.lens_obstruction,occluded=camera.occluded} or nil
    return {tick=slice.tick,time_s=slice.time_s,profile_id=slice.profile_id,rack_calibrated=slice.rack_calibrated,
        mount={time_offset_s=0,lever_arm_body_m={l[1],l[2],l[3]},sensor_to_body_xyzw={q[1],q[2],q[3],q[4]}},
        finale_ranges={station=ranges.station,corridor=ranges.corridor,front=antenna(ranges.front),rear=antenna(ranges.rear)},
        returns=rows,pavement_frame=frame}
end


function F.reconstruct(slice, sector_id)
    assert(Polar.valid_calibrated_header(slice) and slice.profile_id == 'lidar-l6',
        'invalid calibrated finale slice')
    assert(Polar.valid_mount(slice.mount), 'invalid captured finale mount')
    assert(type(slice.finale_ranges) == 'table' and slice.finale_ranges.corridor == sector_id,
        'finale range sector does not match protected batch')
    local camera = slice.pavement_frame ~= nil and F.validate_camera(slice.pavement_frame, slice) or nil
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
