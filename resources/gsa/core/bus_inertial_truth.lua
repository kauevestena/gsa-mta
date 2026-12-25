-- An interval-average physical kinematic model for the original Bus rig.
-- This is explicitly not a raw IMU observation, fixed-rate epoch, or
-- estimated navigation pose. The native source axes are right/forward/up;
-- the original rig axes are forward/left/up.
local M={}
GSA.bus_inertial_truth=M
local S=GSA.science
local gravity=9.80665
local half=math.sqrt(.5)
local rig_axes_to_wagon={0,0,half,half}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function vector(v,n)
    if type(v)~='table' or #v~=n then return false end
    for i=1,n do if not finite(v[i]) then return false end end
    return true
end
local function unit(q)
    return vector(q,4) and math.abs(q[1]^2+q[2]^2+q[3]^2+q[4]^2-1)<1e-6
end
local function conjugate(q)return {-q[1],-q[2],-q[3],q[4]} end
function M.interval(previous,current,delta_ms)
    if not finite(delta_ms) or delta_ms<=0 or delta_ms%1~=0
        or type(previous)~='table' or type(current)~='table'
        or not vector(previous.velocity_enu_mps,3) or not vector(current.velocity_enu_mps,3)
        or not unit(previous.body_to_map_xyzw) or not unit(current.body_to_map_xyzw) then
        return nil,'invalid_kinematic_interval'
    end
    local dt=delta_ms/1000
    local a=S.scale(S.sub(current.velocity_enu_mps,previous.velocity_enu_mps),1/dt)
    local q0=S.compose_rotation(previous.body_to_map_xyzw,rig_axes_to_wagon)
    local q1=S.compose_rotation(current.body_to_map_xyzw,rig_axes_to_wagon)
    -- Original ImuIdealKinematics: body inverse rotates acceleration
    -- minus downward ENU gravity. Here acceleration is an interval mean.
    local f=S.rotate(conjugate(q1),S.add(a,{0,0,gravity}))
    local dq=S.compose_rotation(conjugate(q0),q1)
    local v=math.sqrt(dq[1]^2+dq[2]^2+dq[3]^2)
    local omega={0,0,0}
    if v>1e-12 then
        -- At a half turn the shortest direction is ambiguous.
        if math.abs(dq[4])<1e-12 then return nil,'ambiguous_half_turn' end
        local angle=2*math.atan2(v,math.abs(dq[4]))
        if dq[4]<0 then angle=-angle end
        omega=S.scale({dq[1],dq[2],dq[3]},angle/(dt*v))
    end
    if not vector(a,3) or not vector(f,3) or not vector(omega,3) then return nil,'invalid_kinematic_interval' end
    return {source='native_interval_kinematic_model_not_imu',delta_ms=delta_ms,
        linear_acceleration_enu_mps2=a,ideal_specific_force_body_mps2=f,
        interval_angular_velocity_body_rps=omega}
end
return M
