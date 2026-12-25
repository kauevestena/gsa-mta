-- Original LiveNavigationRig.Advance bounded virtual truth interpolation.
-- Endpoints are actual trusted physical game samples or prepared doubles;
-- generated 100 Hz epochs are ideal simulator inputs, NEVER observations.
local M={}
GSA.bus_truth_resampler=M
local S=GSA.science
local gravity=9.80665
local pi,turn=math.pi,2*math.pi
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function vector(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end
local function copy(v)return {v[1],v[2],v[3]} end
local function integer(n)return finite(n) and n>=0 and n<=9007199254740991 and n%1==0 end
local function wrap(a)return (a+pi)%turn-pi end
local function sample(w)
    if type(w)~='table' or w.pose_source~='native_game_vehicle_truth_not_navigation_or_shutter'
        or type(w.physical_clock)~='table' or w.physical_clock.source~='native_server_tick_not_sensor_epoch'
        or not integer(w.physical_clock.elapsed_ms) or type(w.physical_pose)~='table' then return nil end
    local p=w.physical_pose
    if not vector(p.position_enu_m) or not vector(p.velocity_enu_mps) or not finite(p.heading_cw_from_north_rad)
        or p.heading_cw_from_north_rad<0 or p.heading_cw_from_north_rad>=turn then return nil end
    return {elapsed_ms=w.physical_clock.elapsed_ms,position=copy(p.position_enu_m),velocity=copy(p.velocity_enu_mps),
        yaw=wrap(pi*.5-p.heading_cw_from_north_rad),delta_ms=w.physical_clock.delta_ms}
end
function M.new(witness)
    local first=sample(witness)
    if not first or first.elapsed_ms~=0 or first.delta_ms~=nil then return nil,'invalid_initial_physical_witness' end
    local previous,next_tick=first,1
    return {advance=function(next_witness)
        local next_sample=sample(next_witness)
        if not next_sample then return nil,'invalid_physical_witness' end
        local interval=next_sample.elapsed_ms-previous.elapsed_ms
        if interval<=0 or interval~=next_sample.delta_ms then return nil,'stale_or_skipped_physical_witness' end
        -- Original source rejects physical advance >0.25 s. Preserve
        -- the actual gap, never invent a continuous missing interval.
        if interval>250 then return nil,'physical_gap_exceeds_original_bound' end
        local dt=interval/1000
        local acceleration=S.scale(S.sub(next_sample.velocity,previous.velocity),1/dt)
        local yaw_change=wrap(next_sample.yaw-previous.yaw)
        local omega={0,0,yaw_change/dt}
        if not vector(acceleration) or not vector(omega) then return nil,'invalid_ideal_kinematics' end
        local result={}
        local tick=next_tick
        while tick*10<=next_sample.elapsed_ms do
            local f=(tick*10-previous.elapsed_ms)/interval
            -- These exact millisecond ticks are in the bounded interval.
            if f<0 or f>1 then return nil,'outside_physical_bracket' end
            local position=S.add(S.scale(previous.position,1-f),S.scale(next_sample.position,f))
            local velocity=S.add(S.scale(previous.velocity,1-f),S.scale(next_sample.velocity,f))
            local yaw=previous.yaw+f*yaw_change
            local q={0,0,math.sin(yaw/2),math.cos(yaw/2)}
            local force=S.rotate({-q[1],-q[2],-q[3],q[4]},S.add(acceleration,{0,0,gravity}))
            if not vector(position) or not vector(velocity) or not vector(force) then return nil,'invalid_ideal_kinematics' end
            result[#result+1]={source='original_bounded_virtual_truth_interpolation_not_observation',
                tick=tick,time_s=tick*.01,dt_s=.01,position_enu_m=position,velocity_enu_mps=velocity,
                yaw_rad=yaw,body_to_map_xyzw=q,ideal_specific_force_body_mps2=force,
                ideal_angular_velocity_body_rps=copy(omega),gnss_due=tick%20==0,dmi_due=false}
            tick=tick+1
        end
        previous,next_tick=next_sample,tick
        return result
    end}
end
return M
