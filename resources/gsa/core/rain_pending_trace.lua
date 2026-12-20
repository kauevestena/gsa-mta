-- Detached HIST-08 adapter from already-observed rays to an eligible
-- pending packet. This does not raycast, spend an account's units, or offload.
local Field, Range = GSA.rain_field_reference, GSA.rain_range_replay
local Polar, Capacity = GSA.tunnel_slice, GSA.viaduct_pending
local P = {}
GSA.rain_pending_trace = P

local function finite(v)
    return type(v)=='number' and v==v and math.abs(v)<math.huge
end

local function antenna(a)
    return {origin=a.origin,east=a.east,north=a.north,up=a.up}
end

function P.prepare(field, frame, vehicle)
    if not Field.gates(field) then return nil,'field_gate' end
    if type(frame)~='table' or not Field.slice(frame.tick) or frame.tick==0
            or not Polar.valid_return_array(frame.returns,0,1024) then return nil,'invalid_slice' end
    local retained={}
    for _,r in ipairs(frame.returns) do
        if not Polar.valid_measurement(r) or not finite(r.azimuth_rad) or not finite(r.elevation_rad) then
            return nil,'invalid_slice'
        end
        if Field.keep_measured_range(r.range_m) then
            retained[#retained+1]={azimuth_rad=r.azimuth_rad,elevation_rad=r.elevation_rad,range_m=r.range_m,
                intensity=r.intensity,number=r.number,total=r.total,rain=r.rain}
        end
    end
    if #retained==0 then return nil,'empty' end
    local t=frame.tick/60
    local packet=frame.ranges
    if not pcall(Range.solve,packet,t) then return nil,'invalid_slice' end
    if type(vehicle)~='table' then return nil,'invalid_capacity' end
    local charge,why=Capacity.admit(vehicle.pending_returns,vehicle.pending_slices,vehicle.protected_returns,
        #retained,vehicle.free_units,vehicle.remaining_autonomy_s,vehicle.gimbalina_fled)
    if charge==nil then return nil,why end

    -- Use the nominal sensor estimate, not a physical rack-yaw offset
    -- or a pose reconstructed from truth. The original Office can later
    -- reject a flagged rack, but the measured packet remains pending.
    local profile=Field.profile()
    local h=field.platform=='van' and profile.van_mount_up_m or profile.pickup_mount_up_m
    local mount={lever_arm_body_m={0,0,h},time_offset_s=0,
        sensor_to_body_xyzw={0,math.sin(math.pi/4),0,math.cos(math.pi/4)}}
    local row={corridor=packet.corridor,rack_needs_calibration=field.rack_needs_calibration,
        recorded={tick=frame.tick,time_s=t,profile_id=profile.profile,
            rack_calibrated=not field.rack_needs_calibration,mount=mount,returns=retained,
            rain_ranges={corridor=packet.corridor,station=packet.station,front=antenna(packet.front),rear=antenna(packet.rear)}}}
    return {pending=row,units_taken=charge,pending_returns=vehicle.pending_returns+#retained,
        pending_slices=vehicle.pending_slices+1}
end
