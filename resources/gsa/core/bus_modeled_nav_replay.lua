-- Offline binding of bounded ideal epochs to explicit original sensor draws.
-- A run owns fresh observation and estimator state; a bad input returns
-- no partial trajectory, and no native photo, survey receipt or progress.
local M={}
GSA.bus_modeled_nav_replay=M
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function vector(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function array(a)return type(a)=='table' and #a>0 end
local function clone(v)
    if type(v)~='table' then return v end
    local copy={}
    for k,x in pairs(v) do copy[k]=clone(x) end
    return copy
end
local function apply(epochs,draws,sensor,session,next_tick)
    if not array(epochs) or not array(draws) or #epochs~=#draws then return nil,'invalid_epoch_draw_count' end
    local why
    local observations,estimates={},{}
    for index,row in ipairs(epochs) do
        local input=draws[index]
        local tick=next_tick+index-1
        if type(row)~='table' or type(input)~='table' or row.tick~=tick
            or row.gnss_due~=(tick%20==0) or row.dmi_due~=false
            or not vector(row.position_enu_m) or not vector(row.velocity_enu_mps) or not finite(row.yaw_rad) then
            return nil,'invalid_virtual_epoch'
        end
        local fix,heading
        if row.gnss_due then
            local g=input.gnss
            if type(g)~='table' then return nil,'missing_gnss_epoch_inputs' end
            fix,why=GSA.bus_gnss_observation.synthesize(row.time_s,row.position_enu_m,g.sky,g.common_enu_m,g.unit_draw)
            if not fix then return nil,why end
            heading,why=GSA.bus_gnss_observation.synthesize_heading(row.time_s,math.pi/2-row.yaw_rad,
                row.velocity_enu_mps,fix,g.unit_heading_draw)
            if not heading then return nil,why end
        elseif input.gnss~=nil then
            return nil,'gnss_outside_original_epoch'
        end
        local measured
        measured,why=sensor.observe(row,input.imu)
        if not measured then return nil,why end
        measured.gnss,measured.heading_observation=fix,heading
        local ok
        ok,why=GSA.bus_observed_nav.update(session,measured)
        if not ok then return nil,why end
        observations[index]=measured
        local estimate=GSA.bus_observed_nav.at_shutter(session,row.time_s)
        if estimate then estimates[#estimates+1]=estimate end
    end
    if #observations~=#epochs then return nil,'incomplete_epoch_sequence' end
    return {source='prepared_modeled_navigation_replay_not_native_sensor',observations=observations,
        estimates=estimates,status=session.status}
end
-- An optional bounded incremental consumer. Each candidate batch operates
-- on detached latent state; rejected batches cannot consume an IMU draw,
-- advance a GNSS fix, or expose a partial set of estimated poses.
function M.stream(initial)
    local sensor,why=GSA.bus_mems_observation.new(initial)
    if not sensor then return nil,why end
    local session=GSA.bus_observed_nav.new()
    local next_tick=1
    return {advance=function(epochs,draws)
        if type(epochs)~='table' or type(draws)~='table' or #epochs~=#draws or #epochs>25 then
            return nil,'invalid_bounded_epoch_draw_count'
        end
        if #epochs==0 then
            return {source='prepared_modeled_navigation_replay_not_native_sensor',
                observations={},estimates={},status=session.status}
        end
        local trial_sensor,trial_session=sensor.fork(),clone(session)
        local result,why=apply(epochs,draws,trial_sensor,trial_session,next_tick)
        if not result then return nil,why end
        next_tick=next_tick+#epochs
        sensor,session=trial_sensor,trial_session
        return result
    end}
end

-- The earlier whole replay remains a fresh local, isolated run.
function M.run(epochs,initial,draws)
    if not array(epochs) or not array(draws) or #epochs~=#draws then return nil,'invalid_epoch_draw_count' end
    local sensor,why=GSA.bus_mems_observation.new(initial)
    if not sensor then return nil,why end
    return apply(epochs,draws,sensor,GSA.bus_observed_nav.new(),1)
end
return M
