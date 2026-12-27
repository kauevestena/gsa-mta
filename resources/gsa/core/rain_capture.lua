-- Original HIST-08 server-owned sampler adapter. The caller supplies a
-- trusted, simultaneous field/capacity snapshot and pulse sampler; this
-- module never sets a live vehicle, clock, storage, custody or campaign.
local Field,Range,Pending=assert(GSA.rain_field_reference),assert(GSA.rain_range_replay),assert(GSA.rain_pending_trace)
local Sweep,Science=assert(GSA.tunnel_capture),assert(GSA.science)
local Capture={}
GSA.rain_capture=Capture

local function finite(x)
    return type(x)=='number' and x==x and math.abs(x)<math.huge
end

function Capture.prepare(tick,field,heading_rad,rack_error_rad,vehicle,sample_pulse)
    if not Field.gates(field) then return nil,'field_gate' end
    if not Field.slice(tick) or tick==0 or not finite(heading_rad) or not finite(rack_error_rad)
        or type(sample_pulse)~='function' then return nil,'invalid_slice' end
    if type(vehicle)~='table' then return nil,'invalid_capacity' end
    -- Fix the trusted snapshot for this slice, even if the sampler is
    -- backed by a shared table. The input's original values are not mutated.
    local snapshot={mission=field.mission,product=field.product,active=field.active,enabled=field.enabled,
        owned=field.owned,disabled=field.disabled,rain=field.rain,now_s=field.now_s,expires_at_s=field.expires_at_s,
        platform=field.platform,rack_needs_calibration=field.rack_needs_calibration,
        enu_m={field.enu_m[1],field.enu_m[2],field.enu_m[3]}}
    local capacity={pending_returns=vehicle.pending_returns,pending_slices=vehicle.pending_slices,
        protected_returns=vehicle.protected_returns,free_units=vehicle.free_units,
        remaining_autonomy_s=vehicle.remaining_autonomy_s,gimbalina_fled=vehicle.gimbalina_fled}
    local at=snapshot.enu_m
    local ranges=Range.observe(at,heading_rad,tick)
    if not ranges or not pcall(Range.solve,ranges,tick/60) then return nil,'invalid_slice' end
    local profile=Field.profile()
    local nominal={0,math.sin(math.pi/4),0,math.cos(math.pi/4)}
    local physical=Science.compose_rotation({0,0,math.sin(rack_error_rad/2),math.cos(rack_error_rad/2)},nominal)
    local mount={lever_arm_body_m={0,0,snapshot.platform=='van' and profile.van_mount_up_m or profile.pickup_mount_up_m},
        sensor_to_body_xyzw=physical,time_offset_s=0}
    local function bounded_pulse(origin,direction,max_range,sigma,raining,ch,az,time)
        -- The original physical intersection is truncated at 6 m BEFORE
        -- noise. Pending.prepare separately removes measured ranges > 6 m.
        return sample_pulse(origin,direction,math.min(max_range,profile.max_measured_range_m),sigma,raining,ch,az,time)
    end
    local ok,returns=pcall(Sweep.measure_pulses,tick,profile.profile,at,heading_rad,mount,true,bounded_pulse)
    if not ok then return nil,'invalid_slice' end
    return Pending.prepare(snapshot,{tick=tick,ranges=ranges,returns=returns},capacity)
end
