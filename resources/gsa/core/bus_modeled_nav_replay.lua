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
-- Explicit prepared 32-ray evidence is optional, but a missing or
-- unknown collision result can never be reclassified as a clear ray or
-- a modeled receiver outage. The ground probe and error draws remain
-- independently supplied; no native trace or multipath is invented.
local function cache_hit(cache,position)
    if not cache or not cache.position then return false end
    local x=position[1]-cache.position[1]
    local y=position[2]-cache.position[2]
    local z=position[3]-cache.position[3]
    return x*x+y*y+z*z<1
end
local function gnss_fix(row,g,common,city_bias,cache)
    local hit=cache_hit(cache,row.position_enu_m)
    local errors={common_enu_m=common,unit_draw=g.unit_draw,original_city_cell_bias=city_bias or nil}
    local fix,why,sky
    if hit then
        if g.reuse_cached_sky~=true or g.sky~=nil or g.sky_rays~=nil then
            return nil,'original_sky_cache_hit_requires_reuse'
        end
        fix,why,sky=GSA.bus_gnss_observation._synthesize_from_modeled_sky(row.time_s,
            row.position_enu_m,cache.sky,errors)
    else
        if g.reuse_cached_sky~=nil then return nil,'original_sky_cache_reuse_without_hit' end
        if g.sky_rays==nil then
            if city_bias then return nil,'city_multipath_requires_complete_sky' end
            return GSA.bus_gnss_observation.synthesize(row.time_s,row.position_enu_m,g.sky,common,g.unit_draw)
        end
        local evidence=g.sky_rays
        if g.sky~=nil or type(evidence)~='table' or not vector(evidence.ground_enu_m)
            or type(evidence.rays)~='table' or #evidence.rays~=32 then return nil,'invalid_prepared_sky_evidence' end
        for k in pairs(evidence.rays) do
            if type(k)~='number' or k%1~=0 or k<1 or k>32 then return nil,'invalid_prepared_sky_evidence' end
        end
        -- Cached mode tracks the original vehicle position used as the
        -- sky origin; a fresh witness cannot describe a different probe.
        if cache then
            for k=1,3 do
                if evidence.ground_enu_m[k]~=row.position_enu_m[k] then
                    return nil,'original_sky_cache_probe_position_mismatch'
                end
            end
        end
        errors.multipath_enu_m=evidence.multipath_enu_m
        fix,why,sky=GSA.bus_gnss_observation.synthesize_from_sky_replay(row.time_s,row.position_enu_m,
            evidence.ground_enu_m,function(_,_,index)return evidence.rays[index] end,errors)
        if fix and cache then
            cache.position=clone(row.position_enu_m)
            cache.sky=clone(sky)
        end
    end
    if not fix then return nil,why end
    local witness={source='prepared_32_ray_sky_witness_not_native_trace',tick=row.tick,
        open_rays=sky.open_rays,blocked_rays=sky.blocked_rays,unknown_rays=sky.unknown_rays,
        openness=sky.openness,signal_available=sky.signal_available,near_reflective=sky.near_reflective}
    if cache then witness.original_cache_reused=hit end
    return fix,nil,witness
end

-- Original LiveNavigationRig's shared error process is queried for
-- every GNSS epoch, even during a modeled outage. Explicit unit draws
-- remain prepared simulation inputs; none are exposed to the estimator.
local function common_process(initial)
    if initial.common_error_mode==nil then return false end
    if initial.common_error_mode~='original_correlated_prepared_draws' then
        return nil,'invalid_common_error_mode'
    end
    return GSA.originalCommonGnssReference.new(.5,30)
end
local function city_mode(initial)
    if initial.multipath_mode==nil then return false end
    if initial.multipath_mode~='original_outdoor_city_cell_bias' then return nil,'invalid_multipath_mode' end
    return true
end
local function sky_cache(initial,city_bias)
    if initial.sky_mode==nil then return false end
    if initial.sky_mode~='original_outdoor_city_cache' or not city_bias then
        return nil,'original_sky_cache_requires_city_bias'
    end
    return {}
end
local function apply(epochs,draws,sensor,session,next_tick,common,city_bias,cache)
    if not array(epochs) or not array(draws) or #epochs~=#draws then return nil,'invalid_epoch_draw_count' end
    local why
    local observations,estimates,sky_witnesses={},{},{}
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
            local shared=g.common_enu_m
            if common then
                if shared~=nil then return nil,'ambiguous_common_error_input' end
                local sample=common.sample(row.time_s,g.common_unit_draw)
                if not sample or not sample.accepted then return nil,'invalid_prepared_common_draw' end
                shared=sample.common_enu_m
            elseif g.common_unit_draw~=nil then
                return nil,'correlated_common_mode_required'
            end
            local witness
            fix,why,witness=gnss_fix(row,g,shared,city_bias,cache)
            if witness then sky_witnesses[#sky_witnesses+1]=witness end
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
    local result={source='prepared_modeled_navigation_replay_not_native_sensor',observations=observations,
        estimates=estimates,status=session.status}
    if #sky_witnesses>0 then result.sky_witnesses=sky_witnesses end
    if common then result.common_error_source='original_correlated_prepared_draws_not_measurement' end
    if city_bias then result.multipath_source='original_outdoor_cell_bias_not_measurement' end
    if cache then result.sky_cache_source='original_outdoor_city_sky_cache_not_native_trace' end
    return result
end
-- An optional bounded incremental consumer. Each candidate batch operates
-- on detached latent state; rejected batches cannot consume an IMU draw,
-- advance a GNSS fix, or expose a partial set of estimated poses.
function M.stream(initial)
    local sensor,why=GSA.bus_mems_observation.new(initial)
    if not sensor then return nil,why end
    local common,reason=common_process(initial)
    if common==nil then return nil,reason end
    local city_bias,mode_reason=city_mode(initial)
    if city_bias==nil then return nil,mode_reason end
    local cache,cache_reason=sky_cache(initial,city_bias)
    if cache==nil then return nil,cache_reason end
    local session=GSA.bus_observed_nav.new()
    local next_tick=1
    return {advance=function(epochs,draws)
        if type(epochs)~='table' or type(draws)~='table' or #epochs~=#draws or #epochs>25 then
            return nil,'invalid_bounded_epoch_draw_count'
        end
        if #epochs==0 then
            local result={source='prepared_modeled_navigation_replay_not_native_sensor',
                observations={},estimates={},status=session.status}
            if common then result.common_error_source='original_correlated_prepared_draws_not_measurement' end
            if city_bias then result.multipath_source='original_outdoor_cell_bias_not_measurement' end
            if cache then result.sky_cache_source='original_outdoor_city_sky_cache_not_native_trace' end
            return result
        end
        local trial_sensor,trial_session=sensor.fork(),clone(session)
        local trial_common=common and common.fork() or false
        local trial_cache=cache and clone(cache) or false
        local result,why=apply(epochs,draws,trial_sensor,trial_session,next_tick,trial_common,city_bias,trial_cache)
        if not result then return nil,why end
        next_tick=next_tick+#epochs
        sensor,session,common,cache=trial_sensor,trial_session,trial_common,trial_cache
        return result
    end}
end

-- The earlier whole replay remains a fresh local, isolated run.
function M.run(epochs,initial,draws)
    if not array(epochs) or not array(draws) or #epochs~=#draws then return nil,'invalid_epoch_draw_count' end
    local sensor,why=GSA.bus_mems_observation.new(initial)
    if not sensor then return nil,why end
    local common,reason=common_process(initial)
    if common==nil then return nil,reason end
    local city_bias,mode_reason=city_mode(initial)
    if city_bias==nil then return nil,mode_reason end
    local cache,cache_reason=sky_cache(initial,city_bias)
    if cache==nil then return nil,cache_reason end
    return apply(epochs,draws,sensor,GSA.bus_observed_nav.new(),1,common,city_bias,cache)
end
return M
