-- Original HIST-08 recording conditions for read-only, synthetic practice.
-- This module does not observe or control a live vehicle, clock, or player.
local Site=GSA.rain_reference_layout
local G={}
GSA.rain_field_reference=G
local HZ,SCAN_RATE,AZIMUTHS,HEADS,CHANNELS=60,5,100,2,8
local HOLD_RANGE,SPEED_CAP=6,8

local function finite(n)
    return type(n)=='number' and n==n and math.abs(n)<math.huge
end

function G.night(hour)
    return finite(hour) and hour>=0 and hour<24 and (hour>=20 or hour<6)
end

function G.gates(row)
    if type(row)~='table' or not finite(row.now_s) or not finite(row.expires_at_s) or row.now_s<0
            or type(row.enu_m)~='table' or not finite(row.enu_m[1]) or not finite(row.enu_m[2]) or not finite(row.enu_m[3])
            or type(row.rack_needs_calibration)~='boolean' then
        return false,false
    end
    local capture=row.mission=='HIST-08' and row.product=='point_cloud' and row.enabled==true
        and (row.platform=='pickup' or row.platform=='van') and row.owned==true and row.disabled==false
        and row.rain==true and G.night((row.now_s%86400)/3600) and row.active==true and row.now_s<=row.expires_at_s
        and Site.contains(Site.read(),row.enu_m)
    return capture,capture and not row.rack_needs_calibration
end

function G.opening()
    return {hour=21,rain_intensity=0.8,due_after_s=21600,expires_after_s=27000}
end

function G.profile()
    return {profile='lidar-l5',sensor_count=HEADS,channels_per_sensor=CHANNELS,scan_rate_hz=SCAN_RATE,
        azimuth_samples=AZIMUTHS,physics_hz=HZ,channel_step=1,max_measured_range_m=HOLD_RANGE,
        vehicle_speed_cap_mps=SPEED_CAP,mount_pitch_degrees=90,pickup_mount_up_m=2,van_mount_up_m=2.4}
end

function G.slice(tick)
    if not finite(tick) or tick<0 or tick>=2^43 or tick%1~=0 then return nil end
    local slots=HZ/SCAN_RATE
    local phase=tick%slots
    local first=math.floor(phase*AZIMUTHS/slots)
    local last=math.floor((phase+1)*AZIMUTHS/slots)
    return {tick=tick,slice=phase,azimuth_begin=first,azimuth_end_exclusive=last,
        pulse_slots=(last-first)*HEADS*CHANNELS}
end

function G.keep_measured_range(range_m)
    return finite(range_m) and range_m>0 and range_m<=HOLD_RANGE
end
