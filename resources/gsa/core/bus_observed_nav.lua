-- A small offline observation-to-pose bridge for the car replay.
-- It cannot inspect world truth; the recorder must supply modeled sensor
-- observations separately. Live GNSS simulation and capture are separate.
local B={}
GSA.bus_observed_nav=B
local N=GSA.navigation
-- Shared science / original panoramic rig use X-forward, Y-left, Z-up.
-- The generic MTA navigation filter defines heading using +Y-forward
-- and right/forward/up body axes. Convert both vector inputs and the
-- exported attitude: never rotate only the camera truth.
local sqrt=math.sqrt(.5)
local rig_to_native={0,0,sqrt,sqrt}
local function to_native(v)return {-v[2],v[1],v[3]} end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function vec(a)
    return type(a)=='table' and #a==3 and finite(a[1]) and finite(a[2]) and finite(a[3])
end
local function clone(v)
    if type(v)~='table' then return v end
    local out={}
    for k,x in pairs(v) do out[k]=clone(x) end
    return out
end
function B.new()
    -- The survey car uses MEMS; do not add the higher-platform DMI.
    return {nav=N.new('mems'),status='waiting_gnss'}
end

function B.update(session,row)
    if type(session)~='table' or type(session.nav)~='table' or type(row)~='table'
        or not finite(row.time_s) or row.time_s<0 or not vec(row.accel_body_mps2)
        or not vec(row.gyro_body_rps) then return nil,'invalid_navigation_sample' end
    local last=session.nav.time_s
    if last and row.time_s<=last then return nil,'nonmonotone_navigation_sample' end
    local fix=row.gnss
    if fix~=nil then
        if type(fix)~='table' or (fix.solution~='observed' and fix.solution~='unavailable')
            or (fix.solution=='observed' and (not vec(fix.position_enu_m)
                or not finite(fix.sigma_m) or fix.sigma_m<=0
                or (fix.dop~=nil and (not finite(fix.dop) or fix.dop<=0)))) then return nil,'invalid_gnss_sample' end
    end
    if fix and fix.time_s~=nil and fix.time_s~=row.time_s then return nil,'gnss_epoch_mismatch' end
    local bearing=row.heading_cw_from_north_rad
    local measurement=row.heading_observation
    if measurement~=nil then
        if bearing~=nil or type(measurement)~='table' or measurement.time_s~=row.time_s
            or (measurement.solution~='observed' and measurement.solution~='unavailable') then
            return nil,'invalid_heading_sample'
        end
        if measurement.solution=='observed' then
            if not fix or fix.solution~='observed' or not finite(measurement.heading_cw_from_north_rad)
                or not finite(measurement.sigma_rad) or measurement.sigma_rad<=0 then
                return nil,'invalid_heading_sample'
            end
            bearing=measurement.heading_cw_from_north_rad
        end
    end
    if bearing~=nil and (not finite(bearing) or not fix or fix.solution~='observed') then return nil,'invalid_heading_sample' end
    local nav=clone(session.nav)
    local previous=session.previous_fix
    local current_fix=fix and fix.solution=='observed' and {time_s=row.time_s,
        position_enu_m=clone(fix.position_enu_m),sigma_m=fix.sigma_m,dop=fix.dop} or nil
    local status=session.status
    -- Original LiveNavigationEstimator waits for a current observed
    -- position AND heading, plus a previous fresh measured GNSS fix.
    -- Do not initialize velocity or yaw from vehicle/spawn truth.
    if not nav.initialized then
        nav.time_s=row.time_s
        if fix then
            if not current_fix then status='waiting_gnss'
            elseif bearing==nil then status='waiting_heading'
            else
                local dt=previous and row.time_s-previous.time_s or 0
                if dt<=0 or dt>1 then status='waiting_velocity'
                else
                    local function sigma(p)return math.max(.5,p.sigma_m*math.max(1,(p.dop or 1)*.5))end
                    local pos_sigma,prior_sigma=sigma(current_fix),sigma(previous)
                    local velocity_sigma=math.max(2,math.sqrt(pos_sigma^2+prior_sigma^2)/dt)
                    local ok,why=N.update_gnss(nav,{time_s=row.time_s,position_enu_m=current_fix.position_enu_m,
                        sigma_m=pos_sigma,solution='navigation'})
                    if not ok then return nil,why end
                    nav.velocity_enu_mps=GSA.science.scale(GSA.science.sub(current_fix.position_enu_m,previous.position_enu_m),1/dt)
                    if not vec(nav.velocity_enu_mps) then return nil,'invalid_initial_velocity' end
                    for i=4,6 do nav.P[i][i]=velocity_sigma^2 end
                    ok,why=N.update_heading(nav,bearing,0)
                    if not ok then return nil,why end
                    status='running'
                end
            end
        end
        session.nav=nav
        if current_fix then session.previous_fix=current_fix end
        session.status=status
        return true
    end
    local ok,why=N.predict_imu(nav,{time_s=row.time_s,specific_force_body_mps2=to_native(row.accel_body_mps2),
        angular_rate_body_rps=to_native(row.gyro_body_rps)})
    if not ok then return nil,why end
    if fix and fix.solution=='observed' then
        ok,why=N.update_gnss(nav,{time_s=row.time_s,position_enu_m=fix.position_enu_m,
            sigma_m=fix.sigma_m,solution='navigation'})
        if not ok then return nil,why end
    end
    if bearing~=nil then
        ok,why=N.update_heading(nav,bearing,last and row.time_s-last or 0.2)
        if not ok then return nil,why end
    end
    session.nav=nav
    if current_fix then session.previous_fix=current_fix end
    return true
end

function B.at_shutter(session,t)
    local nav=type(session)=='table' and session.nav or nil
    if not nav or not nav.initialized or not nav.heading_observed then return nil,'navigation_not_initialized' end
    if not finite(t) or math.abs(nav.time_s-t)>1e-6 then return nil,'navigation_epoch_mismatch' end
    return {time_s=t,position_enu_m=clone(nav.position_enu_m),body_to_map_xyzw=GSA.science.compose_rotation(nav.body_to_enu_xyzw,rig_to_native),
        position_sigma_m=N.position_sigma_m(nav),last_gnss_age_s=N.gnss_age_s(nav)}
end

function B.reference_sweep(session,physical,occluded,environment)
    if type(physical)~='table' then return nil,'physical_pose_required' end
    local estimate,why=B.at_shutter(session,physical.time_s)
    if not estimate then return nil,why end
    return GSA.bus_reference_sweep.observe('car',physical,estimate,occluded,environment)
end


-- Unlike the original aligned-clock replay entry, this requires the caller
-- to provide calendar seconds explicitly, never inferred from sensor uptime.
function B.reference_sweep_at_calendar(session,physical,second_of_day,occluded,environment)
    if type(physical)~='table' then return nil,'physical_pose_required' end
    local estimate,why=B.at_shutter(session,physical.time_s)
    if not estimate then return nil,why end
    return GSA.bus_reference_sweep.observe_at_calendar('car',physical,estimate,second_of_day,occluded,environment)
end
